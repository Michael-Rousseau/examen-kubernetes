terraform {
  required_version = ">= 1.10"

  backend "kubernetes" {
    config_path    = "~/.kube/exam-prod.yaml"
    config_context = "exam-prod"
    namespace      = "kube-system"
    secret_suffix  = "2-app"
  }

  required_providers {
    helm       = { source = "hashicorp/helm", version = "~> 3.3" }
    kubectl    = { source = "alekc/kubectl", version = "~> 3.0" }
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

# kubectl_manifest ne valide pas les CRD au plan, contrairement à
# kubernetes_manifest : les ressources personnalisées peuvent être planifiées
# avant que leur CRD existe.
provider "kubectl" {
  config_path      = local.kubeconfig
  config_context   = local.context
  load_config_file = true
}

module "app" {
  source      = "../../../modules/app"
  environment = "prod"
}
