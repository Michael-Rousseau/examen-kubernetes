locals {
  labels = { "app.kubernetes.io/part-of" = "todolist" }
}

resource "kubernetes_namespace_v1" "database" {
  metadata {
    name   = var.namespace
    labels = local.labels
  }
}

# Identifiants de la base. L'opérateur exécute "init.sql" une seule fois, après
# l'initialisation du cluster (postInitSQL) :
# - serial_normalization : sans lui, SERIAL produit des identifiants 64 bits
#   (unique_rowid) que JavaScript arrondit, et le frontend ne peut plus modifier
#   ni supprimer un item ;
# - l'utilisateur de Vault reçoit le rôle admin pour créer et supprimer les
#   rôles dynamiques (phase 3) ; root s'authentifie par certificat, pas par mot
#   de passe.
resource "kubernetes_secret_v1" "credentials" {
  metadata {
    name      = "cockroachdb-credentials"
    namespace = kubernetes_namespace_v1.database.metadata[0].name
    labels    = local.labels
  }

  data = {
    database = var.database_name
    username = var.app_user
    password = var.app_password
    "init.sql" = templatefile("${path.module}/init.sql.tftpl", {
      database_name        = var.database_name
      app_user             = var.app_user
      app_password         = var.app_password
      vault_admin_user     = var.vault_admin_user
      vault_admin_password = var.vault_admin_password
    })
  }
}

resource "helm_release" "cockroachdb" {
  name       = var.release_name
  namespace  = kubernetes_namespace_v1.database.metadata[0].name
  repository = "https://charts.cockroachdb.com/v2"
  chart      = "cockroachdb-chart"
  version    = "26.4.4"
  # Premier tirage de l'image cockroach (508 Mo) : plusieurs minutes par nœud.
  timeout = 900

  values = [yamlencode({
    cockroachdb = {
      crdbCluster = {
        # L'opérateur impose un pod par nœud Kubernetes : autant de nœuds
        # CockroachDB que de nœuds minikube.
        regions = [{
          code          = var.region
          nodes         = 3
          cloudProvider = ""
          namespace     = kubernetes_namespace_v1.database.metadata[0].name
        }]
        dataStore = {
          volumeClaimTemplate = {
            spec = {
              accessModes = ["ReadWriteOnce"]
              resources   = { requests = { storage = "5Gi" } }
              volumeMode  = "Filesystem"
            }
          }
        }
        podTemplate = {
          spec = {
            containers = [{
              name = "cockroachdb"
              env  = []
              resources = {
                requests = { cpu = "250m", memory = "1Gi" }
                limits   = { cpu = "1", memory = "2Gi" }
              }
            }]
          }
        }
        postInitSQL = {
          secretRef = {
            name = kubernetes_secret_v1.credentials.metadata[0].name
            key  = "init.sql"
          }
        }
      }
    }
  })]
}
