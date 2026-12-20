terraform {
  required_version = ">= 1.10"

  backend "kubernetes" {
    config_path    = "~/.kube/exam-prod.yaml"
    config_context = "exam-prod"
    namespace      = "kube-system"
    secret_suffix  = "2-app"
  }

  required_providers {
    kubectl    = { source = "alekc/kubectl", version = "~> 3.0" }
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 3.6" }
    sops       = { source = "carlpett/sops", version = "~> 1.4" }
  }
}

variable "image_tag" {
  description = "Tag des images applicatives, fourni par le Makefile (TF_VAR_image_tag)."
  type        = string
}

locals {
  kubeconfig = pathexpand("~/.kube/exam-prod.yaml")
  context    = "exam-prod"
}

provider "kubernetes" {
  config_path    = local.kubeconfig
  config_context = local.context
}

# kubectl_manifest ne valide pas les CRD au plan, contrairement à
# kubernetes_manifest : les ressources personnalisées peuvent être planifiées
# avant que leur CRD existe.
provider "kubectl" {
  config_path      = local.kubeconfig
  config_context   = local.context
  load_config_file = true
}

data "sops_file" "database" {
  source_file = "${path.module}/../secrets/database.enc.yaml"
}

module "settings" {
  source = "../../../modules/settings"
}

module "app" {
  source             = "../../../modules/app"
  environment        = "prod"
  namespace          = module.settings.app_namespace
  image_tag          = var.image_tag
  database_host      = module.settings.database_host
  database_port      = module.settings.database_port
  database_name      = module.settings.database_name
  database_user      = module.settings.app_database_user
  database_password  = data.sops_file.database.data["app_password"]
  prometheus_release = module.settings.prometheus_release
}
