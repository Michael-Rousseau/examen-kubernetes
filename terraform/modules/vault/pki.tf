locals {
  pki_role = replace(var.tls_host, ".", "-")
}

resource "vault_mount" "pki" {
  path = "pki"
  type = "pki"
  # Plafond des certificats émis par ce moteur, CA racine comprise (10 ans).
  max_lease_ttl_seconds = 315360000
}

# CA racine générée dans Vault : la clé privée ne quitte jamais Vault.
resource "vault_pki_secret_backend_root_cert" "root" {
  backend     = vault_mount.pki.path
  type        = "internal"
  common_name = "todolist ${var.environment} Root CA"
  issuer_name = "root"
  ttl         = "87600h"
}

resource "vault_pki_secret_backend_config_urls" "pki" {
  backend                 = vault_mount.pki.path
  issuing_certificates    = ["http://vault.${var.vault_namespace}.svc:8200/v1/${vault_mount.pki.path}/ca"]
  crl_distribution_points = ["http://vault.${var.vault_namespace}.svc:8200/v1/${vault_mount.pki.path}/crl"]
}

# N'émet que pour app.localhost, sans sous-domaine ni joker.
resource "vault_pki_secret_backend_role" "app" {
  backend            = vault_mount.pki.path
  name               = local.pki_role
  issuer_ref         = vault_pki_secret_backend_root_cert.root.issuer_id
  allowed_domains    = [var.tls_host]
  allow_bare_domains = true
  allow_subdomains   = false
  allow_ip_sans      = false
  server_flag        = true
  client_flag        = false
  max_ttl            = "720h"
}

resource "vault_policy" "pki_app" {
  name   = "pki-${local.pki_role}"
  policy = <<-EOT
    path "${vault_mount.pki.path}/sign/${vault_pki_secret_backend_role.app.name}" {
      capabilities = ["create", "update"]
    }
  EOT
}

# cert-manager se connecte avec un jeton du ServiceAccount vault-issuer, auquel
# il ajoute l'audience "vault" (serviceAccountRef.audiences de l'Issuer).
resource "vault_kubernetes_auth_backend_role" "cert_manager" {
  backend                          = vault_auth_backend.kubernetes.path
  role_name                        = "cert-manager"
  bound_service_account_names      = [var.vault_issuer_service_account]
  bound_service_account_namespaces = [var.app_namespace]
  audience                         = "vault"
  token_policies                   = [vault_policy.pki_app.name]
  token_ttl                        = 600
}

# Journal d'audit sur la sortie standard du pod : chaque émission de
# certificat apparaît dans `kubectl logs vault-0`.
resource "vault_audit" "stdout" {
  type = "file"
  options = {
    file_path = "stdout"
  }
}
