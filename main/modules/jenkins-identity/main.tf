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

# Отдельная папка для ресурсов и полномочий Jenkins.
resource "yandex_resourcemanager_folder" "jenkins_identity" {
  cloud_id    = var.cloud_id
  name        = var.identity_folder_name
  description = var.identity_folder_description
  labels      = local.identity_labels

  lifecycle {
    prevent_destroy = true
  }
}

# Сервисный аккаунт инфраструктурного Jenkins pipeline.
resource "yandex_iam_service_account" "jenkins" {
  folder_id   = yandex_resourcemanager_folder.jenkins_identity.id
  name        = var.service_account_name
  description = var.service_account_description
  labels      = local.identity_labels

  lifecycle {
    prevent_destroy = true
  }
}

# Jenkins может создавать временные ключи в своей Identity Folder.
resource "yandex_resourcemanager_folder_iam_member" "jenkins_ephemeral_key_admin" {
  folder_id = yandex_resourcemanager_folder.jenkins_identity.id
  role      = "iam.serviceAccounts.ephemeralAccessKeyAdmin"
  member    = local.jenkins_service_account_member
}

# Terraform управляет федеративными credentials Jenkins Service Account.
resource "yandex_iam_service_account_iam_member" "terraform_federated_credential_editor" {
  service_account_id = yandex_iam_service_account.jenkins.id
  role               = "iam.serviceAccounts.federatedCredentialEditor"
  member             = local.terraform_service_account_member
}

# Terraform управляет WIF Federation в папке проекта.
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

# Jenkins читает и управляет необходимыми метаданными проекта.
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

resource "yandex_resourcemanager_folder_iam_member" "jenkins_iam_viewer" {
  folder_id = var.project_folder_id
  role      = "iam.viewer"
  member    = local.jenkins_service_account_member
}

resource "yandex_resourcemanager_folder_iam_member" "jenkins_lockbox_viewer" {
  folder_id = var.project_folder_id
  role      = "lockbox.viewer"
  member    = local.jenkins_service_account_member
}

resource "yandex_resourcemanager_folder_iam_member" "jenkins_storage_viewer" {
  folder_id = var.project_folder_id
  role      = "storage.configViewer"
  member    = local.jenkins_service_account_member
}

resource "yandex_resourcemanager_folder_iam_member" "jenkins_resource_manager_auditor" {
  folder_id = var.project_folder_id
  role      = "resource-manager.auditor"
  member    = local.jenkins_service_account_member
}

resource "yandex_resourcemanager_folder_iam_member" "jenkins_container_registry_viewer" {
  folder_id = var.project_folder_id
  role      = "container-registry.viewer"
  member    = local.jenkins_service_account_member
}

# Terraform управляет IAM в Identity Folder.
# Полномочия назначаются только на эту папку.
resource "yandex_resourcemanager_folder_iam_member" "terraform_identity_folder_admin" {
  folder_id = yandex_resourcemanager_folder.jenkins_identity.id
  role      = "resource-manager.admin"
  member    = local.terraform_service_account_member
}

resource "yandex_resourcemanager_folder_iam_member" "terraform_identity_folder_sa_admin" {
  folder_id = yandex_resourcemanager_folder.jenkins_identity.id
  role      = "iam.serviceAccounts.admin"
  member    = local.terraform_service_account_member
}

# Jenkins получает право получать IAM token Terraform Service Account.
# Это не предоставляет Jenkins прямые административные права Terraform SA.
resource "yandex_iam_service_account_iam_member" "jenkins_terraform_token_creator" {
  service_account_id = var.terraform_service_account_id
  role               = "iam.serviceAccounts.tokenCreator"
  member             = local.jenkins_service_account_member
}

# Jenkins может читать информацию о собственных федеративных credentials.
resource "yandex_iam_service_account_iam_member" "jenkins_federated_credential_viewer" {
  service_account_id = yandex_iam_service_account.jenkins.id
  role               = "iam.serviceAccounts.federatedCredentialViewer"
  member             = local.jenkins_service_account_member
}
