resource "yandex_iam_service_account" "terraform" {
  folder_id   = var.folder_id
  name        = var.service_account_name
  description = "Terraform automation service account for the DevOps diploma project"
}

resource "yandex_resourcemanager_folder_iam_member" "terraform_roles" {
  for_each = var.terraform_roles

  folder_id = var.folder_id
  role      = each.value
  member    = "serviceAccount:${yandex_iam_service_account.terraform.id}"
}

resource "yandex_iam_service_account_iam_member" "operator_can_impersonate" {
  count = var.operator_subject == "" ? 0 : 1

  service_account_id = yandex_iam_service_account.terraform.id
  role               = "iam.serviceAccounts.tokenCreator"
  member             = var.operator_subject
}

resource "yandex_iam_service_account_iam_member" "operator_can_create_backend_key" {
  count = var.operator_subject == "" ? 0 : 1

  service_account_id = yandex_iam_service_account.terraform.id
  role               = "iam.serviceAccounts.accessKeyAdmin"
  member             = var.operator_subject
}

resource "yandex_storage_bucket" "terraform_state" {
  folder_id     = var.folder_id
  bucket        = var.bucket_name
  force_destroy = var.destroy_mode

  # Версионирование можно включить позже, после назначения роли storage.admin
  # учётной записи, которая управляет этим бакетом. На начальном этапе Bootstrap сохраняет минимальные права
  # и сначала создаёт закрытый бакет.

}

# Отдельный каталог для Jenkins Identity создаётся привилегированным Bootstrap.
resource "yandex_resourcemanager_folder" "jenkins_identity" {
  cloud_id    = var.cloud_id
  name        = var.jenkins_identity_folder_name
  description = var.jenkins_identity_folder_description
  labels      = var.jenkins_identity_folder_labels
}

# Terraform SA управляет IAM-политикой только отдельного каталога Jenkins Identity.
resource "yandex_resourcemanager_folder_iam_member" "terraform_identity_folder_admin" {
  folder_id = yandex_resourcemanager_folder.jenkins_identity.id
  role      = "resource-manager.admin"
  member    = "serviceAccount:${yandex_iam_service_account.terraform.id}"
}

# Terraform SA создаёт и настраивает Jenkins Service Account в Identity Folder.
resource "yandex_resourcemanager_folder_iam_member" "terraform_identity_folder_sa_admin" {
  folder_id = yandex_resourcemanager_folder.jenkins_identity.id
  role      = "iam.serviceAccounts.admin"
  member    = "serviceAccount:${yandex_iam_service_account.terraform.id}"
}
