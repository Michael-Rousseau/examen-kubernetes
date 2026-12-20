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
