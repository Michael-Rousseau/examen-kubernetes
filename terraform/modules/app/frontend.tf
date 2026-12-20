locals {
  frontend_labels = merge(local.part_of, {
    app                      = "frontend"
    "app.kubernetes.io/name" = "frontend"
  })

  frontend_config = {
    # Lue au build par Vite, pas à l'exécution : l'image est construite avec une
    # valeur vide (chemins relatifs). Gardée ici parce que l'énoncé la demande.
    VITE_API_BASE_URL = ""
    # nginx du frontend relaie /api, /health, /ready et /version vers le backend.
    BACKEND_URL = "http://${kubernetes_service_v1.backend.metadata[0].name}:8000"
  }
}

resource "kubernetes_config_map_v1" "frontend" {
  metadata {
    name      = "frontend-config"
    namespace = kubernetes_namespace_v1.app.metadata[0].name
    labels    = local.frontend_labels
  }

  data = local.frontend_config
}

resource "kubernetes_deployment_v1" "frontend" {
  metadata {
    name      = "frontend"
    namespace = kubernetes_namespace_v1.app.metadata[0].name
    labels    = local.frontend_labels
  }

  spec {
    replicas = local.replicas

    selector {
      match_labels = { app = "frontend" }
    }

    template {
      metadata {
        labels = local.frontend_labels
        annotations = {
          "checksum/config" = sha256(jsonencode(local.frontend_config))
        }
      }

      spec {
        service_account_name = kubernetes_service_account_v1.app.metadata[0].name
        # Le frontend n'appelle jamais l'API Kubernetes : pas de jeton monté.
        automount_service_account_token = false

        container {
          name              = "frontend"
          image             = "exam-kubernetes-frontend:${var.image_tag}"
          image_pull_policy = "IfNotPresent"

          port {
            name           = "http"
            container_port = 80
          }

          env_from {
            config_map_ref {
              name = kubernetes_config_map_v1.frontend.metadata[0].name
            }
          }

          resources {
            requests = { cpu = "50m", memory = "64Mi" }
            limits   = { cpu = "200m", memory = "256Mi" }
          }

          # Sonde sur "/" et non /health : nginx relaie /health au backend, le
          # frontend tomberait avec lui.
          liveness_probe {
            http_get {
              path = "/"
              port = "http"
            }
            period_seconds = 10
          }

          readiness_probe {
            http_get {
              path = "/"
              port = "http"
            }
            period_seconds = 5
          }
        }
      }
    }
  }
}

resource "kubernetes_service_v1" "frontend" {
  metadata {
    name      = "frontend"
    namespace = kubernetes_namespace_v1.app.metadata[0].name
    labels    = local.frontend_labels
  }

  spec {
    selector = { app = "frontend" }

    port {
      name        = "http"
      port        = 80
      target_port = "http"
    }
  }
}
