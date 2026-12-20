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

# selfsigned : exigence de l'énoncé. vault : bonus PKI, état final. Le
# certificat auto-signé reste émis dans les deux cas.
variable "tls_issuer" {
  description = "Émetteur du certificat servi par l'Ingress : selfsigned ou vault."
  type        = string
  default     = "vault"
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

module "settings" {
  source = "../../../modules/settings"
}

module "tls" {
  source                       = "../../../modules/tls"
  environment                  = "prod"
  tls_issuer                   = var.tls_issuer
  app_namespace                = module.settings.app_namespace
  tls_host                     = module.settings.tls_host
  ingress_class                = module.settings.ingress_class
  cert_manager_namespace       = module.settings.cert_manager_namespace
  cert_manager_service_account = module.settings.cert_manager_release
  vault_namespace              = module.settings.vault_namespace
  vault_issuer_service_account = module.settings.vault_issuer_service_account
}
