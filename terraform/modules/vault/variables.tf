variable "environment" {
  description = "Environnement cible : dev ou prod."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment doit valoir dev ou prod."
  }
}

variable "vault_namespace" {
  description = "Namespace de Vault."
  type        = string
}

variable "vault_service_account" {
  description = "ServiceAccount du pod Vault, qui appelle l'API Kubernetes."
  type        = string
}

variable "app_namespace" {
  description = "Namespace de l'application."
  type        = string
}

variable "app_service_account" {
  description = "ServiceAccount de l'application, autorisé à se connecter à Vault."
  type        = string
}

variable "database_host" {
  description = "FQDN du service SQL de la base."
  type        = string
}

variable "database_port" {
  description = "Port SQL de la base."
  type        = number
}

variable "database_name" {
  description = "Base sur laquelle Vault crée les rôles dynamiques."
  type        = string
}

variable "vault_admin_user" {
  description = "Utilisateur SQL de Vault, créé à l'initialisation de la base."
  type        = string
}

variable "vault_admin_password" {
  description = "Mot de passe de l'utilisateur SQL de Vault."
  type        = string
  sensitive   = true
}

variable "tls_host" {
  description = "Seul nom pour lequel la PKI émet des certificats."
  type        = string
}

variable "vault_issuer_service_account" {
  description = "ServiceAccount dont cert-manager présente le jeton à Vault."
  type        = string
}
