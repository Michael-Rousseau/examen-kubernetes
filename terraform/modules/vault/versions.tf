terraform {
  required_providers {
    kubernetes = { source = "hashicorp/kubernetes", version = ">= 3.6" }
    vault      = { source = "hashicorp/vault", version = ">= 5.14" }
  }
}
