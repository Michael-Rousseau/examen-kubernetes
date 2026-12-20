# Constantes partagées entre couches. La couche app est appliquée avant la base
# (ordre de l'énoncé) : elle ne peut pas lire les sorties de la couche database,
# donc les deux lisent leurs valeurs communes ici.

locals {
  database_namespace = "db"
  database_release   = "cockroachdb"
}

output "app_namespace" {
  value = "todolist"
}

output "database_namespace" {
  value = local.database_namespace
}

output "database_release" {
  value = local.database_release
}

# Service créé par l'opérateur CockroachDB : "<release>-public".
output "database_host" {
  value = "${local.database_release}-public.${local.database_namespace}.svc.cluster.local"
}

output "database_port" {
  value = 26257
}

output "database_name" {
  value = "tpkubernetes"
}

output "app_database_user" {
  value = "todolist"
}

output "vault_admin_database_user" {
  value = "vault_admin"
}

# Doit correspondre au label topology.kubernetes.io/region posé par `make up`.
output "cockroachdb_region" {
  value = "minikube"
}

# Release kube-prometheus-stack. L'énoncé lit le mot de passe Grafana dans le
# Secret "<release>-grafana", et Prometheus ne retient que les ServiceMonitor et
# PrometheusRule portant le label release=<release>.
output "prometheus_release" {
  value = "prometheus"
}

output "monitoring_namespace" {
  value = "monitoring"
}

# Release Vault : le chart crée le service "vault" et le ServiceAccount "vault".
output "vault_namespace" {
  value = "vault"
}

output "vault_release" {
  value = "vault"
}

output "app_service_account" {
  value = "todolist-app"
}

output "tls_host" {
  value = "app.localhost"
}

output "ingress_class" {
  value = "nginx"
}

# Release cert-manager : le chart crée le ServiceAccount "cert-manager", qui
# demande les jetons du ServiceAccount vault-issuer pour s'authentifier à Vault.
output "cert_manager_namespace" {
  value = "cert-manager"
}

output "cert_manager_release" {
  value = "cert-manager"
}

output "vault_issuer_service_account" {
  value = "vault-issuer"
}

output "logging_namespace" {
  value = "logging"
}
