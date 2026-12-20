terraform {
  required_version = ">= 1.10"

  backend "kubernetes" {
    config_path    = "~/.kube/exam-prod.yaml"
    config_context = "exam-prod"
    namespace      = "kube-system"
    secret_suffix  = "3-vault"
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

# Joint via le port-forward ouvert par `make deploy`. Port distinct de la dev
# (8200) pour qu'un port-forward oublié ne puisse pas viser l'autre environnement.
# Le token vient de VAULT_TOKEN.
provider "vault" {
  address = "http://127.0.0.1:8201"
}

module "vault" {
  source      = "../../../modules/vault"
  environment = "prod"
}
