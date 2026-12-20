variable "environment" {
  description = "Environnement cible : dev ou prod."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment doit valoir dev ou prod."
  }
}

variable "tls_issuer" {
  description = "Émetteur du certificat servi par l'Ingress : selfsigned (énoncé) ou vault (bonus PKI)."
  type        = string

  validation {
    condition     = contains(["selfsigned", "vault"], var.tls_issuer)
    error_message = "tls_issuer doit valoir selfsigned ou vault."
  }
}

variable "app_namespace" {
  description = "Namespace de l'application, de ses Issuers et de son Ingress."
  type        = string
}

variable "tls_host" {
  description = "Nom DNS servi en HTTPS."
  type        = string
}

variable "ingress_class" {
  description = "IngressClass du contrôleur."
  type        = string
}

variable "cert_manager_namespace" {
  description = "Namespace de cert-manager."
  type        = string
}

variable "cert_manager_service_account" {
  description = "ServiceAccount du contrôleur cert-manager."
  type        = string
}

variable "vault_namespace" {
  description = "Namespace de Vault."
  type        = string
}

variable "vault_issuer_service_account" {
  description = "ServiceAccount dont cert-manager présente le jeton à Vault."
  type        = string
}
