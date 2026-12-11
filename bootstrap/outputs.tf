output "terraform_service_account_id" {
  description = "Идентификатор сервисного аккаунта, используемого основными конфигурациями Terraform."
  value       = yandex_iam_service_account.terraform.id
}

output "terraform_service_account_name" {
  description = "Имя сервисного аккаунта Terraform."
  value       = yandex_iam_service_account.terraform.name
}

output "state_bucket_name" {
  description = "Имя закрытого бакета Object Storage для удалённого хранения Terraform State."
  value       = yandex_storage_bucket.terraform_state.bucket
}

output "jenkins_identity_folder_id" {
  description = "Идентификатор отдельного каталога Jenkins Identity."
  value       = yandex_resourcemanager_folder.jenkins_identity.id
}
