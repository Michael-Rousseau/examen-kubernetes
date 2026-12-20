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
