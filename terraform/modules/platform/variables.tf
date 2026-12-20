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

variable "prometheus_release" {
  description = "Nom de la release kube-prometheus-stack."
  type        = string
}

variable "monitoring_namespace" {
  description = "Namespace de Prometheus, Alertmanager et Grafana."
  type        = string
}

variable "vault_namespace" {
  description = "Namespace de Vault."
  type        = string
}

variable "vault_release" {
  description = "Nom de la release Vault (service et ServiceAccount du même nom)."
  type        = string
}

variable "cert_manager_namespace" {
  description = "Namespace de cert-manager."
  type        = string
}

variable "cert_manager_release" {
  description = "Nom de la release cert-manager (et de son ServiceAccount)."
  type        = string
}

variable "ingress_class" {
  description = "Nom de l'IngressClass créée par le contrôleur."
  type        = string
}

variable "logging_namespace" {
  description = "Namespace d'OpenSearch, OpenSearch Dashboards et Fluent Bit."
  type        = string
}
