locals {
  replicas = var.environment == "prod" ? 2 : 1
  part_of  = { "app.kubernetes.io/part-of" = "todolist" }
}

resource "kubernetes_namespace_v1" "app" {
  metadata {
    name   = var.namespace
    labels = local.part_of
  }
}

resource "kubernetes_service_account_v1" "app" {
  metadata {
    name      = "todolist-app"
    namespace = kubernetes_namespace_v1.app.metadata[0].name
    labels    = local.part_of
  }
}

# Le backend crée des pods de test (POST /api/test-pod) : seul droit accordé.
resource "kubernetes_role_v1" "pod_creator" {
  metadata {
    name      = "pod-creator"
    namespace = kubernetes_namespace_v1.app.metadata[0].name
    labels    = local.part_of
  }

  rule {
    api_groups = [""]
    resources  = ["pods"]
    verbs      = ["create"]
  }
}

resource "kubernetes_role_binding_v1" "app_pod_creator" {
  metadata {
    name      = "todolist-app-pod-creator"
    namespace = kubernetes_namespace_v1.app.metadata[0].name
    labels    = local.part_of
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "Role"
    name      = kubernetes_role_v1.pod_creator.metadata[0].name
  }

  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account_v1.app.metadata[0].name
    namespace = kubernetes_namespace_v1.app.metadata[0].name
  }
}
