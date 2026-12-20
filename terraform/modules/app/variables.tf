variable "environment" {
  description = "Environnement cible : dev ou prod."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment doit valoir dev ou prod."
  }
}

variable "namespace" {
  description = "Namespace de l'application."
  type        = string
}

variable "image_tag" {
  description = "Tag des images backend et frontend (commit du code applicatif)."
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
  description = "Nom de la base applicative."
  type        = string
}

variable "database_user" {
  description = "Utilisateur SQL du backend."
  type        = string
}

variable "database_password" {
  description = "Mot de passe SQL du backend."
  type        = string
  sensitive   = true
}

variable "prometheus_release" {
  description = "Release kube-prometheus-stack : Prometheus ne retient que les ressources labellisées release=<release>."
  type        = string
}
