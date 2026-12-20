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
