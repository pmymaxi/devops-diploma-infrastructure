locals {
  terraform_service_account_member = (
    "serviceAccount:${var.terraform_service_account_id}"
  )

  jenkins_service_account_member = (
    "serviceAccount:${yandex_iam_service_account.jenkins.id}"
  )

  identity_labels = merge(var.labels, {
    managed_by = "terraform"
    component  = "jenkins-identity"
  })
}

resource "yandex_resourcemanager_folder" "jenkins_identity" {
  cloud_id    = var.cloud_id
  name        = var.identity_folder_name
  description = var.identity_folder_description
  labels      = local.identity_labels

  lifecycle {
    prevent_destroy = true
  }
}

resource "yandex_iam_service_account" "jenkins" {
  folder_id   = yandex_resourcemanager_folder.jenkins_identity.id
  name        = var.service_account_name
  description = var.service_account_description
  labels      = local.identity_labels

  lifecycle {
    prevent_destroy = true
  }
}

# Эта папка выделена исключительно для идентификации Jenkins.
# В этой папке размещается только сервисный аккаунт Jenkins для инфраструктурных задач.
resource "yandex_resourcemanager_folder_iam_member" "jenkins_ephemeral_key_admin" {
  folder_id = yandex_resourcemanager_folder.jenkins_identity.id
  role      = "iam.serviceAccounts.ephemeralAccessKeyAdmin"
  member    = local.jenkins_service_account_member
}

# Существующему сервисному аккаунту Terraform разрешено управлять федеративными учётными данными
# этого сервисного аккаунта Jenkins, но права администратора сервисных аккаунтов ему не выдаются.
resource "yandex_iam_service_account_iam_member" "terraform_federated_credential_editor" {
  service_account_id = yandex_iam_service_account.jenkins.id
  role               = "iam.serviceAccounts.federatedCredentialEditor"
  member             = local.terraform_service_account_member
}

# Существующая идентичность Terraform управляет WIF-федерацией в папке проекта.
resource "yandex_resourcemanager_folder_iam_member" "terraform_wif_federation_editor" {
  folder_id = var.project_folder_id
  role      = "iam.workloadIdentityFederations.editor"
  member    = local.terraform_service_account_member
}

resource "yandex_resourcemanager_folder_iam_member" "terraform_wif_federation_user" {
  folder_id = var.project_folder_id
  role      = "iam.workloadIdentityFederations.user"
  member    = local.terraform_service_account_member
}

# Jenkins управляет Compute и группами безопасности Kubernetes.
# Дополнительные роли предоставляют только необходимые права чтения метаданных
# IAM, Lockbox, Container Registry и отдельного публичного JWKS-бакета.
resource "yandex_resourcemanager_folder_iam_member" "jenkins_compute_editor" {
  folder_id = var.project_folder_id
  role      = "compute.editor"
  member    = local.jenkins_service_account_member
}

resource "yandex_resourcemanager_folder_iam_member" "jenkins_vpc_security_groups_admin" {
  folder_id = var.project_folder_id
  role      = "vpc.securityGroups.admin"
  member    = local.jenkins_service_account_member
}
# Jenkins читает метаданные IAM-ресурсов, которыми управляет единый Terraform root.
resource "yandex_resourcemanager_folder_iam_member" "jenkins_iam_viewer" {
  folder_id = var.project_folder_id
  role      = "iam.viewer"
  member    = local.jenkins_service_account_member
}

# Jenkins читает метаданные секретов Lockbox без доступа к их содержимому.
resource "yandex_resourcemanager_folder_iam_member" "jenkins_lockbox_viewer" {
  folder_id = var.project_folder_id
  role      = "lockbox.viewer"
  member    = local.jenkins_service_account_member
}

# Jenkins читает метаданные объектов и бакетов Object Storage.
resource "yandex_resourcemanager_folder_iam_member" "jenkins_storage_viewer" {
  folder_id = var.project_folder_id
  role      = "storage.configViewer"
  member    = local.jenkins_service_account_member
}

# Jenkins читает политики доступа проектной папки.
# Изменение назначенных ролей этой ролью не разрешается.
resource "yandex_resourcemanager_folder_iam_member" "jenkins_resource_manager_auditor" {
  folder_id = var.project_folder_id
  role      = "resource-manager.auditor"
  member    = local.jenkins_service_account_member
}

# Jenkins читает метаданные и политики доступа Container Registry.
resource "yandex_resourcemanager_folder_iam_member" "jenkins_container_registry_viewer" {
  folder_id = var.project_folder_id
  role      = "container-registry.viewer"
  member    = local.jenkins_service_account_member
}

# Jenkins читает метки объектов только в выделенном JWKS-бакете.
# Доступ к Terraform State и другим бакетам этой ролью не предоставляется.
resource "yandex_storage_bucket_iam_binding" "jenkins_kubernetes_jwks_reader" {
  bucket = var.kubernetes_jwks_bucket_name
  role   = "storage.viewer"

  members = [
    local.jenkins_service_account_member
  ]
}


# Jenkins может читать сведения о собственной федеративной учётной записи.
# Управление федеративными учётными данными остаётся за Terraform.
resource "yandex_iam_service_account_iam_member" "jenkins_federated_credential_viewer" {
  service_account_id = yandex_iam_service_account.jenkins.id
  role               = "iam.serviceAccounts.federatedCredentialViewer"
  member             = local.jenkins_service_account_member
}
