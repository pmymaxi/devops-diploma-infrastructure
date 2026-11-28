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

output "foundation_backend_key" {
  description = "Рекомендуемый ключ S3 backend для постоянного состояния Foundation."
  value       = "foundation/terraform.tfstate"
}

output "cluster_backend_key" {
  description = "Рекомендуемый ключ S3 backend для состояния временного кластера Kubernetes."
  value       = "cluster/terraform.tfstate"
}
