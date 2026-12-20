# Pile de logs de l'énoncé, avec ses fichiers de valeurs (resources/) tels
# quels. Pas d'attente Helm : OpenSearch télécharge ses plugins au démarrage
# (plusieurs minutes), et une attente expirée laisserait une release "failed"
# hors de l'état Terraform, impossible à réappliquer sans la désinstaller.
locals {
  resources_dir    = "${path.module}/../../../resources"
  fluentbit_values = yamldecode(file("${local.resources_dir}/values-fluentbit.yaml"))
  provided_parsers = local.fluentbit_values.extraConfigMaps[0].data["custom_parsers.conf"]

  # Correctif du parseur uvicorn_access fourni : il exige un horodatage en tête
  # de ligne, qu'uvicorn n'écrit pas (`INFO:     10.244.1.1:60776 - "GET /ready
  # HTTP/1.1" 200 OK`). Aucune ligne du backend ne correspondait, et méthode,
  # chemin et code n'étaient jamais extraits. L'horodatage devient optionnel.
  custom_parsers = replace(
    local.provided_parsers,
    "^(?<time>\\d{4}-\\d{2}-\\d{2} \\d{2}:\\d{2}:\\d{2}) (?<level>",
    "^(?:(?<time>\\d{4}-\\d{2}-\\d{2} \\d{2}:\\d{2}:\\d{2}) )?(?<level>",
  )
}

resource "kubernetes_namespace_v1" "logging" {
  metadata {
    name = var.logging_namespace
  }
}

# Le chart fluent-bit actuel ignore la clé extraConfigMaps du fichier de
# valeurs : le ConfigMap des parseurs, monté par extraVolumes, doit exister à
# part (le `kubectl create configmap` de l'énoncé). Contenu repris du fichier.
resource "kubernetes_config_map_v1" "fluent_bit_parsers" {
  metadata {
    name      = local.fluentbit_values.extraConfigMaps[0].name
    namespace = kubernetes_namespace_v1.logging.metadata[0].name
  }

  data = { "custom_parsers.conf" = local.custom_parsers }

  lifecycle {
    precondition {
      condition     = local.custom_parsers != local.provided_parsers
      error_message = "Regex uvicorn_access introuvable dans resources/values-fluentbit.yaml : le correctif ne s'applique plus."
    }
  }
}

resource "helm_release" "opensearch" {
  name       = "opensearch"
  namespace  = kubernetes_namespace_v1.logging.metadata[0].name
  repository = "https://opensearch-project.github.io/helm-charts"
  chart      = "opensearch"
  version    = "3.11.0"
  wait       = false

  values = [
    file("${local.resources_dir}/values-opensearch.yaml"),
    # Surcharge : pas d'installation de plugins au démarrage. Le réseau de cette
    # machine inspecte le TLS (Cloudflare Gateway) avec une CA que le magasin
    # Java de l'image ne connaît pas : le téléchargement échoue (PKIX path
    # building failed) et OpenSearch redémarre en boucle. ingest-attachment et
    # mapper-size ne servent pas à la collecte de logs.
    yamlencode({ plugins = { enabled = false } }),
  ]
}

resource "helm_release" "opensearch_dashboards" {
  name       = "opensearch-dashboards"
  namespace  = kubernetes_namespace_v1.logging.metadata[0].name
  repository = "https://opensearch-project.github.io/helm-charts"
  chart      = "opensearch-dashboards"
  version    = "3.10.0"
  wait       = false

  values = [file("${local.resources_dir}/values-opensearch-dashboards.yaml")]

  depends_on = [helm_release.opensearch]
}

resource "helm_release" "fluent_bit" {
  name       = "fluent-bit"
  namespace  = kubernetes_namespace_v1.logging.metadata[0].name
  repository = "https://fluent.github.io/helm-charts"
  chart      = "fluent-bit"
  version    = "0.59.1"
  wait       = false

  values = [
    file("${local.resources_dir}/values-fluentbit.yaml"),
    # Les parseurs sont montés en subPath, que Kubernetes ne met jamais à jour :
    # ce hash redémarre les pods quand ils changent.
    yamlencode({ podAnnotations = { "checksum/custom-parsers" = sha256(local.custom_parsers) } }),
  ]

  depends_on = [kubernetes_config_map_v1.fluent_bit_parsers, helm_release.opensearch]
}
