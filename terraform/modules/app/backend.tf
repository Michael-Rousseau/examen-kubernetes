locals {
  backend_labels = merge(local.part_of, {
    app                      = "backend"
    "app.kubernetes.io/name" = "backend"
  })

  backend_config = {
    APP_NAME    = "todolist-backend"
    APP_VERSION = var.image_tag
    DB_HOST     = var.database_host
    DB_PORT     = tostring(var.database_port)
    DB_NAME     = var.database_name
    # CockroachDB n'accepte l'authentification par mot de passe qu'en TLS.
    # psycopg2 s'appuie sur libpq, qui lit cette variable : aucun changement de code.
    PGSSLMODE = "require"
    # Hors TTY, Python bufferise stdout : les print() de l'application
    # n'atteindraient jamais les logs du pod.
    PYTHONUNBUFFERED = "1"
  }
}

resource "kubernetes_config_map_v1" "backend" {
  metadata {
    name      = "backend-config"
    namespace = kubernetes_namespace_v1.app.metadata[0].name
    labels    = local.backend_labels
  }

  data = local.backend_config
}

resource "kubernetes_secret_v1" "backend_database" {
  metadata {
    name      = "backend-database"
    namespace = kubernetes_namespace_v1.app.metadata[0].name
    labels    = local.backend_labels
  }

  data = {
    DB_USER     = var.database_user
    DB_PASSWORD = var.database_password
  }
}

resource "kubernetes_deployment_v1" "backend" {
  metadata {
    name      = "backend"
    namespace = kubernetes_namespace_v1.app.metadata[0].name
    labels    = local.backend_labels
  }

  # L'énoncé déploie la base après l'application : le backend reste non prêt
  # (/ready en 503) jusque-là, attendre son rollout bloquerait cette couche.
  wait_for_rollout = false

  spec {
    replicas = local.replicas

    selector {
      match_labels = { app = "backend" }
    }

    template {
      metadata {
        labels = local.backend_labels
        # env_from ne relit pas la ConfigMap ni le Secret : sans ce hash, les
        # modifier ne redémarrerait pas les pods.
        annotations = {
          "checksum/config" = sha256(jsonencode(local.backend_config))
          "checksum/secret" = sha256(jsonencode(kubernetes_secret_v1.backend_database.data))
        }
      }

      spec {
        service_account_name = kubernetes_service_account_v1.app.metadata[0].name

        container {
          name              = "backend"
          image             = "exam-kubernetes-backend:${var.image_tag}"
          image_pull_policy = "IfNotPresent"

          port {
            name           = "http"
            container_port = 8000
          }

          env_from {
            config_map_ref {
              name = kubernetes_config_map_v1.backend.metadata[0].name
            }
          }

          env_from {
            secret_ref {
              name = kubernetes_secret_v1.backend_database.metadata[0].name
            }
          }

          resources {
            requests = { cpu = "100m", memory = "128Mi" }
            limits   = { cpu = "500m", memory = "512Mi" }
          }

          liveness_probe {
            http_get {
              path = "/health"
              port = "http"
            }
            initial_delay_seconds = 5
            period_seconds        = 10
          }

          # /ready ouvre une connexion TLS à la base à chaque appel.
          readiness_probe {
            http_get {
              path = "/ready"
              port = "http"
            }
            period_seconds  = 5
            timeout_seconds = 3
          }
        }
      }
    }
  }
}

resource "kubernetes_service_v1" "backend" {
  metadata {
    name      = "backend"
    namespace = kubernetes_namespace_v1.app.metadata[0].name
    labels    = local.backend_labels
  }

  spec {
    selector = { app = "backend" }

    # Port nommé "http" : le ServiceMonitor de la phase 2 le désigne par ce nom.
    port {
      name        = "http"
      port        = 8000
      target_port = "http"
    }
  }
}
