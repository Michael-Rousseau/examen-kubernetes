terraform {
  required_version = ">= 1.10"

  # L'état vit dans le cluster qu'il décrit : supprimer le cluster supprime l'état,
  # et rien (secrets déchiffrés compris) n'est écrit sur le disque ni dans git.
  backend "kubernetes" {
    config_path    = "~/.kube/exam-prod.yaml"
    config_context = "exam-prod"
    namespace      = "kube-system"
    secret_suffix  = "1-platform"
  }

  required_providers {
    helm       = { source = "hashicorp/helm", version = "~> 3.3" }
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 3.6" }
  }
}

locals {
  kubeconfig = pathexpand("~/.kube/exam-prod.yaml")
  context    = "exam-prod"
}

provider "kubernetes" {
  config_path    = local.kubeconfig
  config_context = local.context
}

provider "helm" {
  kubernetes = {
    config_path    = local.kubeconfig
    config_context = local.context
  }
}

module "settings" {
  source = "../../../modules/settings"
}

module "platform" {
  source                 = "../../../modules/platform"
  environment            = "prod"
  cockroachdb_region     = module.settings.cockroachdb_region
  prometheus_release     = module.settings.prometheus_release
  monitoring_namespace   = module.settings.monitoring_namespace
  vault_namespace        = module.settings.vault_namespace
  vault_release          = module.settings.vault_release
  cert_manager_namespace = module.settings.cert_manager_namespace
  cert_manager_release   = module.settings.cert_manager_release
  ingress_class          = module.settings.ingress_class
  logging_namespace      = module.settings.logging_namespace
}
