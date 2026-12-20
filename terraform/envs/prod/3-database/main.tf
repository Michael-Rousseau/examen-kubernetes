terraform {
  required_version = ">= 1.10"

  backend "kubernetes" {
    config_path    = "~/.kube/exam-prod.yaml"
    config_context = "exam-prod"
    namespace      = "kube-system"
    secret_suffix  = "3-database"
  }

  required_providers {
    helm       = { source = "hashicorp/helm", version = "~> 3.3" }
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 3.6" }
    sops       = { source = "carlpett/sops", version = "~> 1.4" }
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

data "sops_file" "database" {
  source_file = "${path.module}/../secrets/database.enc.yaml"
}

module "settings" {
  source = "../../../modules/settings"
}

module "database" {
  source               = "../../../modules/database"
  environment          = "prod"
  namespace            = module.settings.database_namespace
  release_name         = module.settings.database_release
  region               = module.settings.cockroachdb_region
  database_name        = module.settings.database_name
  app_user             = module.settings.app_database_user
  app_password         = data.sops_file.database.data["app_password"]
  vault_admin_user     = module.settings.vault_admin_database_user
  vault_admin_password = data.sops_file.database.data["vault_admin_password"]
}
