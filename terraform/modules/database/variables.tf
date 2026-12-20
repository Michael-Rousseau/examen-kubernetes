variable "environment" {
  description = "Environnement cible : dev ou prod."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment doit valoir dev ou prod."
  }
}

variable "namespace" {
  description = "Namespace de la base."
  type        = string
}

variable "release_name" {
  description = "Nom de la release Helm ; l'opérateur en dérive le service <release>-public."
  type        = string
}

variable "region" {
  description = "Région CockroachDB, égale au label topology.kubernetes.io/region des nœuds."
  type        = string
}

variable "database_name" {
  description = "Base applicative créée à l'initialisation."
  type        = string
}

variable "app_user" {
  description = "Utilisateur SQL du backend."
  type        = string
}

variable "app_password" {
  description = "Mot de passe SQL du backend."
  type        = string
  sensitive   = true
}

variable "vault_admin_user" {
  description = "Utilisateur SQL dont Vault se sert pour créer les identifiants dynamiques."
  type        = string
}

variable "vault_admin_password" {
  description = "Mot de passe de l'utilisateur SQL de Vault."
  type        = string
  sensitive   = true
}
