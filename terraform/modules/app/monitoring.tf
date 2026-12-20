locals {
  # Sélecteur par défaut de kube-prometheus-stack (serviceMonitorSelector et
  # ruleSelector) : sans ce label, Prometheus ignore les ressources.
  prometheus_labels = { release = var.prometheus_release }
}

resource "kubectl_manifest" "backend_service_monitor" {
  yaml_body = yamlencode({
    apiVersion = "monitoring.coreos.com/v1"
    kind       = "ServiceMonitor"
    metadata = {
      name      = "backend"
      namespace = kubernetes_namespace_v1.app.metadata[0].name
      labels    = merge(local.backend_labels, local.prometheus_labels)
    }
    spec = {
      selector = { matchLabels = { app = "backend" } }
      endpoints = [{
        port     = kubernetes_service_v1.backend.spec[0].port[0].name
        path     = "/metrics"
        interval = "15s"
        relabelings = [
          {
            sourceLabels = ["__meta_kubernetes_pod_name"]
            targetLabel  = "pod_name"
          },
          {
            sourceLabels = ["__meta_kubernetes_namespace"]
            targetLabel  = "namespace"
          },
        ]
      }]
    }
  })
}

# Règles fournies par l'énoncé. Seul écart : la description de HighErrorRate
# appliquait humanizePercentage à une valeur déjà multipliée par 100 (15 %
# s'affichait "1500%%").
resource "kubectl_manifest" "backend_alerts" {
  yaml_body = yamlencode({
    apiVersion = "monitoring.coreos.com/v1"
    kind       = "PrometheusRule"
    metadata = {
      name      = "backend-alerts"
      namespace = kubernetes_namespace_v1.app.metadata[0].name
      labels    = merge({ app = "backend" }, local.prometheus_labels)
    }
    spec = {
      groups = [{
        name     = "backend.rules"
        interval = "30s"
        rules = [
          {
            alert  = "BackendDown"
            expr   = <<-EOT
              up{namespace="todolist",service="backend"} == 0
              or
              (absent(up{namespace="todolist",service="backend"}) == 1)
            EOT
            for    = "2m"
            labels = { severity = "critical", component = "backend" }
            annotations = {
              summary     = "Backend is down"
              description = "Le backend n'expose plus de métriques depuis 2 minutes. Le service est probablement down."
            }
          },
          {
            alert  = "HighErrorRate"
            expr   = <<-EOT
              (
                sum(rate(http_requests_total{namespace="todolist",status=~"5.."}[5m])) by (route)
                /
                sum(rate(http_requests_total{namespace="todolist"}[5m])) by (route)
              ) * 100 > 10
            EOT
            for    = "5m"
            labels = { severity = "warning", component = "backend" }
            annotations = {
              summary     = "Taux d'erreurs 5xx élevé sur {{ $labels.route }}"
              description = "Le taux d'erreurs 5xx est de {{ $value | humanize }}% sur la route {{ $labels.route }} (seuil: 10%)"
            }
          },
          {
            alert  = "HighLatency"
            expr   = <<-EOT
              histogram_quantile(0.95,
                sum(rate(http_request_duration_seconds_bucket{namespace="todolist"}[5m])) by (le, route)
              ) > 1
            EOT
            for    = "5m"
            labels = { severity = "warning", component = "backend" }
            annotations = {
              summary     = "Latence p95 élevée sur {{ $labels.route }}"
              description = "La latence p95 est de {{ $value | humanize }}s sur la route {{ $labels.route }} (seuil: 1s)"
            }
          },
          {
            alert  = "BackendNotReady"
            expr   = <<-EOT
              up{namespace="todolist",service="backend"} == 1
              and
              rate(http_requests_total{namespace="todolist",route="/ready",status="503"}[1m]) > 0
            EOT
            for    = "2m"
            labels = { severity = "warning", component = "backend" }
            annotations = {
              summary     = "Backend not ready"
              description = "Le backend retourne 503 sur /ready, la base de données est probablement inaccessible."
            }
          },
          {
            alert  = "HighInflightRequests"
            expr   = "sum(http_inflight_requests{namespace=\"todolist\"}) > 100"
            for    = "2m"
            labels = { severity = "warning", component = "backend" }
            annotations = {
              summary     = "Trop de requêtes en cours"
              description = "Il y a {{ $value }} requêtes en cours de traitement (seuil: 100)"
            }
          },
        ]
      }]
    }
  })
}

# Le sidecar de Grafana charge toute ConfigMap labellisée grafana_dashboard=1,
# dans tous les namespaces : le dashboard est provisionné sans import manuel.
# uid fixe pour garder la même URL d'un déploiement à l'autre.
resource "kubernetes_config_map_v1" "backend_dashboard" {
  metadata {
    name      = "backend-dashboard"
    namespace = kubernetes_namespace_v1.app.metadata[0].name
    labels    = merge(local.backend_labels, { grafana_dashboard = "1" })
  }

  data = {
    "backend.json" = jsonencode(merge(
      jsondecode(file("${path.module}/../../../resources/dashboard.json")),
      { uid = "todolist-backend" },
    ))
  }
}
