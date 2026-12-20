resource "helm_release" "cockroachdb_operator" {
  name             = "crdb-operator"
  namespace        = "cockroach-operator"
  create_namespace = true
  repository       = "https://charts.cockroachdb.com/v2"
  chart            = "cockroachdb-operator-chart"
  version          = "1.2.0"
  timeout          = 600

  values = [yamlencode({
    # Un opérateur hautement disponible n'apporte rien sur minikube.
    numReplicas = 1
    cloudRegion = var.cockroachdb_region
  })]
}

resource "helm_release" "kube_prometheus_stack" {
  name             = var.prometheus_release
  namespace        = var.monitoring_namespace
  create_namespace = true
  repository       = "https://prometheus-community.github.io/helm-charts"
  chart            = "kube-prometheus-stack"
  version          = "96.9.1"
  timeout          = 900

  values = [yamlencode({
    # kubeadm (donc minikube) n'expose les métriques de ces composants que sur
    # 127.0.0.1 : Prometheus ne peut pas les joindre et leurs alertes "Down"
    # resteraient déclenchées en permanence. kube-proxy écoute sur 0.0.0.0 et
    # reste supervisé.
    kubeControllerManager = { enabled = false }
    kubeScheduler         = { enabled = false }
    kubeEtcd              = { enabled = false }
  })]
}

resource "helm_release" "vault" {
  name             = var.vault_release
  namespace        = var.vault_namespace
  create_namespace = true
  repository       = "https://helm.releases.hashicorp.com"
  chart            = "vault"
  version          = "0.35.0"

  values = [yamlencode({
    server = {
      # Mode dev imposé par l'énoncé : Vault démarre initialisé et descellé, avec
      # le token root "root" et un stockage en mémoire. Un redémarrage du pod
      # efface toute la configuration ; `make apply LAYER=4-vault` la recrée.
      dev = { enabled = true }
    }
    # Aucun pod ne se fait injecter de sidecar Vault.
    injector = { enabled = false }
    ui       = { enabled = true }
  })]
}

resource "helm_release" "cert_manager" {
  name             = var.cert_manager_release
  namespace        = var.cert_manager_namespace
  create_namespace = true
  repository       = "https://charts.jetstack.io"
  chart            = "cert-manager"
  version          = "v1.22.0"

  values = [yamlencode({
    # Les CRD (Issuer, Certificate...) sont installées avec le chart et
    # conservées à sa désinstallation (crds.keep, valeur par défaut) pour ne
    # pas supprimer en cascade les certificats existants.
    crds = { enabled = true }
  })]
}

# Projet archivé en mars 2026 (dernière version 1.15.1, plus de correctifs de
# sécurité). Gardé parce que l'énoncé l'impose (IngressClass nginx,
# namespace ingress-nginx) ; en production : Gateway API ou un contrôleur
# maintenu.
resource "helm_release" "ingress_nginx" {
  name             = "ingress-nginx"
  namespace        = "ingress-nginx"
  create_namespace = true
  repository       = "https://kubernetes.github.io/ingress-nginx"
  chart            = "ingress-nginx"
  version          = "4.15.1"
  # Helm attendrait une IP externe pour le Service LoadBalancer, que minikube
  # n'attribue qu'avec `minikube tunnel` lancé : l'installation échouerait par
  # timeout, et le job post-installation qui injecte la CA du webhook
  # d'admission ne tournerait jamais (tout Ingress serait alors refusé).
  wait = false

  values = [yamlencode({
    controller = {
      ingressClassResource = { name = var.ingress_class }
      # Service LoadBalancer : `minikube tunnel` lui attribue 127.0.0.1. Ports
      # 8080/8443 plutôt que 80/443 : sur macOS, le tunnel exige sudo pour un
      # port inférieur à 1024, et on n'a pas les droits administrateur sur la
      # machine. L'application est donc sur https://app.localhost:8443.
      service = {
        type  = "LoadBalancer"
        ports = { http = 8080, https = 8443 }
      }
    }
  })]
}
