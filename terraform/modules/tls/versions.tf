terraform {
  required_providers {
    kubectl    = { source = "alekc/kubectl", version = ">= 3.0" }
    kubernetes = { source = "hashicorp/kubernetes", version = ">= 3.6" }
  }
}
