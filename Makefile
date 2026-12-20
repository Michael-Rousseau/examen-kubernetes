# Deux environnements isolés, chacun avec son cluster minikube et son kubeconfig.
# Impossible de séparer dev et prod par namespace : l'énoncé impose les
# namespaces "todolist" et "db", et le backend crée ses pods de test dans
# "todolist" en dur.

ENV ?= dev
ifeq ($(filter $(ENV),dev prod),)
$(error ENV doit valoir dev ou prod (reçu : "$(ENV)"))
endif

PROFILE := exam-$(ENV)
# minikube écrit son contexte dans ce fichier au lieu de ~/.kube/config :
# aucune commande lancée d'ici ne peut viser un autre cluster.
export KUBECONFIG := $(HOME)/.kube/exam-$(ENV).yaml
# Clé age de l'environnement : celle de dev ne déchiffre pas les secrets de prod.
export SOPS_AGE_KEY_FILE := $(HOME)/.config/sops/age/exam-$(ENV).agekey
# Les dossiers Terraform partagent les mêmes providers : un seul téléchargement.
export TF_PLUGIN_CACHE_DIR := $(HOME)/.terraform.d/plugin-cache

TF_ENV_DIR := terraform/envs/$(ENV)
# Ordre de l'énoncé (application avant base), puis les CRD et Vault avant les
# couches qui s'en servent.
LAYERS := 1-platform 2-app 3-database 4-vault 5-tls
# La prod exige de relire le plan avant chaque apply.
TF_APPLY_FLAGS := $(if $(filter dev,$(ENV)),-auto-approve)
# La couche 4-vault parle à Vault : port-forward le temps de la commande. Le
# token "root" est celui du mode dev imposé par l'énoncé.
VAULT_LAYER := 4-vault
WITH_VAULT := VAULT_TOKEN=root scripts/with-vault.sh $(ENV)

# Réglages identiques en dev et en prod : ce qui marche en dev marche en prod.
K8S_VERSION := v1.37.0
# resources/values-fluentbit.yaml lit /var/lib/docker/containers.
CONTAINER_RUNTIME := docker
# L'opérateur CockroachDB impose une anti-affinité stricte : un pod CockroachDB
# par nœud Kubernetes. 3 nœuds pour un cluster CockroachDB de 3 nœuds.
NODES := 3
# Par nœud : 3 × 5g = 15g, Docker Desktop doit disposer d'au moins 20 Go.
CPUS := 3
MEMORY := 5g
REGION := minikube

KUBECTL := minikube -p $(PROFILE) kubectl -- --context $(PROFILE)

BACKEND_IMAGE := exam-kubernetes-backend
FRONTEND_IMAGE := exam-kubernetes-frontend
# Tag = commit du code applicatif, jamais "latest" : avec "latest", Kubernetes
# force imagePullPolicy=Always et cherche l'image sur Docker Hub au lieu de
# prendre celle chargée dans minikube.
APP_CHANGES := $(shell git status --porcelain -- backend frontend)
TAG := $(shell git log -1 --format=%h -- backend frontend)$(if $(APP_CHANGES),-dirty)
# Terraform déploie le tag construit et chargé par ce Makefile, jamais un autre.
export TF_VAR_image_tag := $(TAG)

DURATION ?= 600

.PHONY: help up stop delete status images load tf-init tf-validate deploy apply init-db traffic \
	wait-1-platform wait-2-app wait-3-database wait-4-vault wait-5-tls

help:
	@echo "Environnement : ENV=dev (défaut) ou ENV=prod   ->  cluster $(PROFILE)"
	@echo "  make up       crée ou démarre le cluster"
	@echo "  make stop     arrête le cluster (libère la RAM)"
	@echo "  make delete   supprime le cluster (prod : CONFIRM=exam-prod)"
	@echo "  make status   état du cluster, nœuds, images chargées"
	@echo "  make images   build backend + frontend, tag $(TAG)"
	@echo "  make load     charge les images $(TAG) dans le cluster"
	@echo "  make tf-init      terraform init des couches ($(LAYERS))"
	@echo "  make tf-validate  validation Terraform, sans cluster"
	@echo "  make deploy       applique les couches dans l'ordre (prod : plan relu)"
	@echo "  make apply LAYER=2-app   applique une seule couche (TF_ARGS='-var …' en plus)"
	@echo "  make init-db      crée la table items (resources/init_db.py)"
	@echo "  make traffic      trafic varié pendant DURATION s (défaut $(DURATION))"

up:
	minikube start -p $(PROFILE) \
		--driver=docker \
		--container-runtime=$(CONTAINER_RUNTIME) \
		--kubernetes-version=$(K8S_VERSION) \
		--nodes=$(NODES) --cpus=$(CPUS) --memory=$(MEMORY)
	@# Le provisioner hostpath par défaut ne gère pas le multi-nœud (minikube #12360).
	@# local-path (WaitForFirstConsumer) crée le volume sur le nœud où le pod a été
	@# planifié, ce que l'anti-affinité de CockroachDB exige.
	minikube -p $(PROFILE) addons disable storage-provisioner
	minikube -p $(PROFILE) addons disable default-storageclass
	minikube -p $(PROFILE) addons enable storage-provisioner-rancher
	$(KUBECTL) patch storageclass local-path \
		-p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'
	@# L'init container CockroachDB lit région et zone sur le nœud, labels que
	@# minikube ne pose pas. Une zone par nœud : CockroachDB répartit ses répliques
	@# entre zones.
	$(KUBECTL) label nodes --all topology.kubernetes.io/region=$(REGION) --overwrite
	for node in $$($(KUBECTL) get nodes -o name); do \
		$(KUBECTL) label $$node topology.kubernetes.io/zone=$${node#node/} --overwrite; \
	done
	@# kubectl top et les colonnes CPU/MEM de k9s : consommation réelle face aux
	@# requests/limits.
	minikube -p $(PROFILE) addons enable metrics-server

stop:
	minikube stop -p $(PROFILE)

delete:
	@if [ "$(ENV)" = prod ] && [ "$(CONFIRM)" != exam-prod ]; then \
		echo "Suppression de exam-prod refusée : relancer avec CONFIRM=exam-prod"; exit 1; \
	fi
	minikube delete -p $(PROFILE)

status:
	minikube -p $(PROFILE) status
	$(KUBECTL) get nodes -L topology.kubernetes.io/region,topology.kubernetes.io/zone
	$(KUBECTL) get storageclass
	@minikube -p $(PROFILE) image ls | grep exam-kubernetes || echo "(aucune image exam-kubernetes chargée)"

images:
	docker build -t $(BACKEND_IMAGE):$(TAG) ./backend
	docker build -t $(FRONTEND_IMAGE):$(TAG) --build-arg VITE_API_BASE_URL="" ./frontend

# La prod ne reçoit que des images construites depuis un commit : une image
# "-dirty" n'est pas reproductible.
load:
	@case "$(ENV):$(TAG)" in prod:*-dirty) \
		echo "Refusé : backend/ ou frontend/ ont des modifications non commitées (tag $(TAG))"; exit 1;; \
	esac
	@# minikube image load sort en succès même si l'image n'existe pas.
	@docker image inspect $(BACKEND_IMAGE):$(TAG) $(FRONTEND_IMAGE):$(TAG) >/dev/null \
		|| { echo "Images $(TAG) absentes : lancer make images"; exit 1; }
	minikube -p $(PROFILE) image load $(BACKEND_IMAGE):$(TAG)
	minikube -p $(PROFILE) image load $(FRONTEND_IMAGE):$(TAG)

tf-init:
	@mkdir -p $(TF_PLUGIN_CACHE_DIR)
	@for layer in $(LAYERS); do \
		echo "== $(ENV)/$$layer"; \
		terraform -chdir=$(TF_ENV_DIR)/$$layer init -input=false || exit 1; \
	done

# Sans backend : vérifie le code même quand le cluster est arrêté.
tf-validate:
	@mkdir -p $(TF_PLUGIN_CACHE_DIR)
	@for layer in $(LAYERS); do \
		echo "== $(ENV)/$$layer"; \
		terraform -chdir=$(TF_ENV_DIR)/$$layer init -backend=false -input=false >/dev/null \
			&& terraform -chdir=$(TF_ENV_DIR)/$$layer validate || exit 1; \
	done

# Déploiement complet depuis un cluster neuf, puis création de la table items.
deploy: tf-init
	@for layer in $(LAYERS); do \
		echo "== $(ENV)/$$layer"; \
		$(MAKE) --no-print-directory wait-$$layer || exit 1; \
		wrap=""; [ "$$layer" = "$(VAULT_LAYER)" ] && wrap="$(WITH_VAULT)"; \
		env $$wrap terraform -chdir=$(TF_ENV_DIR)/$$layer apply $(TF_APPLY_FLAGS) || exit 1; \
	done
	$(MAKE) --no-print-directory init-db

# Ce que chaque couche exige du cluster avant d'être appliquée. Sur un cluster
# neuf, les couches s'enchaînent plus vite que les opérateurs ne démarrent.
wait-1-platform wait-2-app:
	@true

# L'opérateur CockroachDB crée ses CRD à son démarrage, après que Helm a rendu la main.
wait-3-database:
	$(KUBECTL) wait --for=condition=Established --timeout=300s \
		crd/crdbclusters.crdb.cockroachlabs.com crd/crdbnodes.crdb.cockroachlabs.com

# Vault vérifie sa connexion à la base avec vault_admin, créé par le SQL
# d'initialisation de l'opérateur, et vault-0 doit répondre au port-forward.
wait-4-vault:
	$(KUBECTL) -n db wait --for=condition=PostInitSQLApplied --timeout=1200s crdbcluster/cockroachdb
	$(KUBECTL) -n vault wait --for=condition=Ready --timeout=600s pod/vault-0

# Le webhook d'admission d'ingress-nginx valide l'Ingress : Helm n'attend pas
# ce chart (voir modules/platform), on attend donc le contrôleur ici.
wait-5-tls:
	$(KUBECTL) -n ingress-nginx wait --for=condition=Available --timeout=600s deploy/ingress-nginx-controller

apply:
	@test -n "$(LAYER)" || { echo "LAYER requis, par exemple : make apply LAYER=2-app"; exit 1; }
	terraform -chdir=$(TF_ENV_DIR)/$(LAYER) init -input=false >/dev/null
	$(if $(filter $(VAULT_LAYER),$(LAYER)),$(WITH_VAULT)) terraform -chdir=$(TF_ENV_DIR)/$(LAYER) apply $(TF_APPLY_FLAGS) $(TF_ARGS)

# Étape 9 de l'énoncé : init_db.py n'est pas dans l'image, on le copie dans un
# pod backend qui a déjà les variables DB_* et PGSSLMODE.
init-db:
	@pod=$$($(KUBECTL) -n todolist get pod -l app=backend -o jsonpath='{.items[0].metadata.name}') \
		&& $(KUBECTL) cp resources/init_db.py todolist/$$pod:/tmp/init_db.py \
		&& $(KUBECTL) -n todolist exec $$pod -- python3 /tmp/init_db.py

# Lancé depuis le cluster avec l'image du backend, déjà présente sur les nœuds.
traffic:
	$(KUBECTL) -n todolist run traffic-$$(date +%s) --rm -i --restart=Never \
		--image=exam-kubernetes-backend:$(TAG) --image-pull-policy=IfNotPresent \
		--env=DURATION=$(DURATION) --command -- python - < scripts/traffic.py
