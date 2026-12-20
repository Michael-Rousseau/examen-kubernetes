locals {
  # Vault tourne dans le cluster : il joint l'API avec le jeton et la CA de son
  # propre ServiceAccount.
  kubernetes_host = "https://kubernetes.default.svc"
}

# Authentification Kubernetes : une application se connecte à Vault avec le
# jeton de son ServiceAccount. Vault le fait valider par l'API (TokenReview),
# droit que le chart accorde à son ServiceAccount (system:auth-delegator).
resource "vault_auth_backend" "kubernetes" {
  type = "kubernetes"
}

resource "vault_kubernetes_auth_backend_config" "kubernetes" {
  backend         = vault_auth_backend.kubernetes.path
  kubernetes_host = local.kubernetes_host
}

# Jeton Vault de 15 minutes qui ne permet que de lire des identifiants SQL
# en lecture seule. L'audience empêche de rejouer un jeton émis pour l'API
# Kubernetes elle-même.
resource "vault_kubernetes_auth_backend_role" "app" {
  backend                          = vault_auth_backend.kubernetes.path
  role_name                        = var.app_service_account
  bound_service_account_names      = [var.app_service_account]
  bound_service_account_namespaces = [var.app_namespace]
  audience                         = "vault"
  token_policies                   = [vault_policy.database_readonly.name]
  token_ttl                        = 900
  token_max_ttl                    = 3600
}

# Moteur de secrets Kubernetes : Vault délivre des jetons d'accès au cluster
# qui expirent seuls, ici en lecture seule sur le namespace de l'application.
resource "kubernetes_service_account_v1" "reader" {
  metadata {
    name      = "todolist-reader"
    namespace = var.app_namespace
  }
}

resource "kubernetes_role_v1" "reader" {
  metadata {
    name      = "todolist-reader"
    namespace = var.app_namespace
  }

  rule {
    api_groups = ["", "apps"]
    resources  = ["pods", "pods/log", "services", "configmaps", "deployments", "replicasets"]
    verbs      = ["get", "list", "watch"]
  }
}

resource "kubernetes_role_binding_v1" "reader" {
  metadata {
    name      = "todolist-reader"
    namespace = var.app_namespace
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "Role"
    name      = kubernetes_role_v1.reader.metadata[0].name
  }

  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account_v1.reader.metadata[0].name
    namespace = var.app_namespace
  }
}

# Seul droit de Vault dans le namespace : émettre des jetons pour ce
# ServiceAccount-là.
resource "kubernetes_role_v1" "vault_token_issuer" {
  metadata {
    name      = "vault-token-issuer"
    namespace = var.app_namespace
  }

  rule {
    api_groups     = [""]
    resources      = ["serviceaccounts/token"]
    resource_names = [kubernetes_service_account_v1.reader.metadata[0].name]
    verbs          = ["create"]
  }
}

resource "kubernetes_role_binding_v1" "vault_token_issuer" {
  metadata {
    name      = "vault-token-issuer"
    namespace = var.app_namespace
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "Role"
    name      = kubernetes_role_v1.vault_token_issuer.metadata[0].name
  }

  subject {
    kind      = "ServiceAccount"
    name      = var.vault_service_account
    namespace = var.vault_namespace
  }
}

resource "vault_kubernetes_secret_backend" "kubernetes" {
  path            = "kubernetes"
  kubernetes_host = local.kubernetes_host
}

resource "vault_kubernetes_secret_backend_role" "reader" {
  backend                       = vault_kubernetes_secret_backend.kubernetes.path
  name                          = kubernetes_service_account_v1.reader.metadata[0].name
  allowed_kubernetes_namespaces = [var.app_namespace]
  service_account_name          = kubernetes_service_account_v1.reader.metadata[0].name
  token_default_ttl             = 600
  token_max_ttl                 = 3600
}
