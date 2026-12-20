variable "environment" {
  description = "Environnement cible : dev ou prod."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment doit valoir dev ou prod."
  }
}

variable "cockroachdb_region" {
  description = "Région CockroachDB, égale au label topology.kubernetes.io/region des nœuds."
  type        = string
}
