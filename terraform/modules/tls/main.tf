locals {
  labels             = { "app.kubernetes.io/part-of" = "todolist" }
  selfsigned_secret  = "${replace(var.tls_host, ".", "-")}-tls"
  vault_secret       = "${replace(var.tls_host, ".", "-")}-vault-tls"
  use_vault          = var.tls_issuer == "vault"
  ingress_tls_secret = local.use_vault ? local.vault_secret : local.selfsigned_secret
}

# Émetteur et certificat auto-signés demandés par l'énoncé. Toujours présents :
# la bascule vers Vault ne change que le secret servi par l'Ingress.
resource "kubectl_manifest" "selfsigned_issuer" {
  yaml_body = yamlencode({
    apiVersion = "cert-manager.io/v1"
    kind       = "Issuer"
    metadata = {
      name      = "selfsigned"
      namespace = var.app_namespace
      labels    = local.labels
    }
    spec = { selfSigned = {} }
  })
}

resource "kubectl_manifest" "selfsigned_certificate" {
  yaml_body = yamlencode({
    apiVersion = "cert-manager.io/v1"
    kind       = "Certificate"
    metadata = {
      name      = local.selfsigned_secret
      namespace = var.app_namespace
      labels    = local.labels
    }
    spec = {
      secretName = local.selfsigned_secret
      commonName = var.tls_host
      dnsNames   = [var.tls_host]
      issuerRef  = { name = "selfsigned", kind = "Issuer" }
    }
  })

  depends_on = [kubectl_manifest.selfsigned_issuer]
}

# Bonus PKI Vault. cert-manager ne lit aucun jeton stocké : il en demande un,
# de courte durée, pour le ServiceAccount vault-issuer (TokenRequest). C'est
# son seul droit dans le namespace.
resource "kubernetes_service_account_v1" "vault_issuer" {
  count = local.use_vault ? 1 : 0

  metadata {
    name      = var.vault_issuer_service_account
    namespace = var.app_namespace
    labels    = local.labels
  }
}

resource "kubernetes_role_v1" "vault_issuer_token" {
  count = local.use_vault ? 1 : 0

  metadata {
    name      = "${var.vault_issuer_service_account}-token"
    namespace = var.app_namespace
    labels    = local.labels
  }

  rule {
    api_groups     = [""]
    resources      = ["serviceaccounts/token"]
    resource_names = [var.vault_issuer_service_account]
    verbs          = ["create"]
  }
}

resource "kubernetes_role_binding_v1" "vault_issuer_token" {
  count = local.use_vault ? 1 : 0

  metadata {
    name      = "${var.vault_issuer_service_account}-token"
    namespace = var.app_namespace
    labels    = local.labels
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "Role"
    name      = kubernetes_role_v1.vault_issuer_token[0].metadata[0].name
  }

  subject {
    kind      = "ServiceAccount"
    name      = var.cert_manager_service_account
    namespace = var.cert_manager_namespace
  }
}

resource "kubectl_manifest" "vault_issuer" {
  count = local.use_vault ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "cert-manager.io/v1"
    kind       = "Issuer"
    metadata = {
      name      = "vault"
      namespace = var.app_namespace
      labels    = local.labels
    }
    spec = {
      vault = {
        server = "http://vault.${var.vault_namespace}.svc:8200"
        path   = "pki/sign/${replace(var.tls_host, ".", "-")}"
        auth = {
          kubernetes = {
            role      = "cert-manager"
            mountPath = "/v1/auth/kubernetes"
            serviceAccountRef = {
              name = kubernetes_service_account_v1.vault_issuer[0].metadata[0].name
              # Audience attendue par le rôle Vault "cert-manager".
              audiences = ["vault"]
            }
          }
        }
      }
    }
  })

  depends_on = [kubernetes_role_binding_v1.vault_issuer_token]
}

# Durée alignée sur le max_ttl du rôle PKI : Vault tronquerait une durée plus longue.
resource "kubectl_manifest" "vault_certificate" {
  count = local.use_vault ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "cert-manager.io/v1"
    kind       = "Certificate"
    metadata = {
      name      = local.vault_secret
      namespace = var.app_namespace
      labels    = local.labels
    }
    spec = {
      secretName  = local.vault_secret
      commonName  = var.tls_host
      dnsNames    = [var.tls_host]
      duration    = "720h"
      renewBefore = "240h"
      issuerRef   = { name = "vault", kind = "Issuer" }
    }
  })

  depends_on = [kubectl_manifest.vault_issuer]
}

resource "kubernetes_ingress_v1" "app" {
  metadata {
    name      = "todolist"
    namespace = var.app_namespace
    labels    = local.labels
  }

  spec {
    ingress_class_name = var.ingress_class

    tls {
      hosts       = [var.tls_host]
      secret_name = local.ingress_tls_secret
    }

    rule {
      host = var.tls_host

      http {
        path {
          path      = "/api"
          path_type = "Prefix"
          backend {
            service {
              name = "backend"
              port {
                number = 8000
              }
            }
          }
        }

        # Le frontend relaie aussi /health, /ready et /version au backend.
        path {
          path      = "/"
          path_type = "Prefix"
          backend {
            service {
              name = "frontend"
              port {
                number = 80
              }
            }
          }
        }
      }
    }
  }

  depends_on = [kubectl_manifest.selfsigned_certificate, kubectl_manifest.vault_certificate]
}
