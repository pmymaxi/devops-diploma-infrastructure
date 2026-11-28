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
  folder_id = var.folder_id
  bucket    = var.bucket_name

  # Версионирование можно включить позже, после назначения роли storage.admin
  # учётной записи, которая управляет этим бакетом. На начальном этапе Bootstrap сохраняет минимальные права
  # и сначала создаёт закрытый бакет.

  lifecycle {
    prevent_destroy = true
  }
}
