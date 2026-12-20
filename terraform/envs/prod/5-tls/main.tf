terraform {
  required_version = ">= 1.10"

  backend "kubernetes" {
    config_path    = "~/.kube/exam-prod.yaml"
    config_context = "exam-prod"
    namespace      = "kube-system"
    secret_suffix  = "5-tls"
  }

  required_providers {
    kubectl    = { source = "alekc/kubectl", version = "~> 3.0" }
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

provider "kubectl" {
  config_path      = local.kubeconfig
  config_context   = local.context
  load_config_file = true
}

module "tls" {
  source      = "../../../modules/tls"
  environment = "prod"
}
