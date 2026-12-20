terraform {
  required_version = ">= 1.10"

  backend "kubernetes" {
    config_path    = "~/.kube/exam-prod.yaml"
    config_context = "exam-prod"
    namespace      = "kube-system"
    secret_suffix  = "4-vault"
  }

  required_providers {
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 3.6" }
    sops       = { source = "carlpett/sops", version = "~> 1.4" }
    vault      = { source = "hashicorp/vault", version = "~> 5.14" }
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

# Joint via le port-forward ouvert par scripts/with-vault.sh (make apply
# LAYER=4-vault). Port distinct de la dev (8200) : un port-forward oublié ne
# peut pas viser l'autre environnement. Le token vient de VAULT_TOKEN.
provider "vault" {
  address = "http://127.0.0.1:8201"
}

data "sops_file" "database" {
  source_file = "${path.module}/../secrets/database.enc.yaml"
}

module "settings" {
  source = "../../../modules/settings"
}

module "vault" {
  source                       = "../../../modules/vault"
  environment                  = "prod"
  vault_namespace              = module.settings.vault_namespace
  vault_service_account        = module.settings.vault_release
  app_namespace                = module.settings.app_namespace
  app_service_account          = module.settings.app_service_account
  database_host                = module.settings.database_host
  database_port                = module.settings.database_port
  database_name                = module.settings.database_name
  vault_admin_user             = module.settings.vault_admin_database_user
  vault_admin_password         = data.sops_file.database.data["vault_admin_password"]
  tls_host                     = module.settings.tls_host
  vault_issuer_service_account = module.settings.vault_issuer_service_account
}
