locals {
  kubernetes_jwks_file = "${path.module}/.generated/cluster-jwks.json"

  kubernetes_jwks_url = format(
    "https://storage.yandexcloud.net/%s/%s",
    yandex_storage_bucket.kubernetes_jwks.bucket,
    var.kubernetes_jwks_object_key
  )

  jenkins_kubernetes_external_subject_id = format(
    "system:serviceaccount:%s:%s",
    var.kubernetes_jenkins_namespace,
    var.kubernetes_jenkins_service_account_name
  )
}

resource "yandex_storage_object" "kubernetes_jwks" {
  bucket       = yandex_storage_bucket.kubernetes_jwks.bucket
  key          = var.kubernetes_jwks_object_key
  source       = local.kubernetes_jwks_file
  source_hash  = filemd5(local.kubernetes_jwks_file)
  content_type = "application/json"
}

resource "yandex_iam_workload_identity_oidc_federation" "jenkins_kubernetes" {
  name        = "${var.resource_prefix}-jenkins-kubernetes"
  folder_id   = var.folder_id
  description = "OIDC-федерация для инфраструктурных агентов Jenkins в self-hosted Kubernetes"
  issuer      = var.kubernetes_oidc_issuer
  audiences   = [var.kubernetes_oidc_audience]
  jwks_url    = local.kubernetes_jwks_url
  disabled    = false

  labels = {
    component  = "jenkins-wif"
    managed_by = "terraform"
    project    = "devops-diploma"
  }

  depends_on = [yandex_storage_object.kubernetes_jwks]
}

resource "yandex_iam_workload_identity_federated_credential" "jenkins_kubernetes" {
  service_account_id  = var.jenkins_service_account_id
  federation_id       = yandex_iam_workload_identity_oidc_federation.jenkins_kubernetes.id
  external_subject_id = local.jenkins_kubernetes_external_subject_id
}
