terraform {
  required_providers {
    helm       = { source = "hashicorp/helm", version = ">= 3.3" }
    kubectl    = { source = "alekc/kubectl", version = ">= 3.0" }
    kubernetes = { source = "hashicorp/kubernetes", version = ">= 3.6" }
    sops       = { source = "carlpett/sops", version = ">= 1.4" }
  }
}
