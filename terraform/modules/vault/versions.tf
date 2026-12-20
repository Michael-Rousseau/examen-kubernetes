terraform {
  required_providers {
    kubernetes = { source = "hashicorp/kubernetes", version = ">= 3.6" }
    sops       = { source = "carlpett/sops", version = ">= 1.4" }
    vault      = { source = "hashicorp/vault", version = ">= 5.14" }
  }
}
