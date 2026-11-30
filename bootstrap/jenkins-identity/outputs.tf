output "jenkins_identity_folder_id" {
  description = "Идентификатор отдельной папки Jenkins Identity"
  value       = yandex_resourcemanager_folder.jenkins_identity.id
}

output "jenkins_service_account_id" {
  description = "Идентификатор сервисного аккаунта Jenkins для инфраструктурных задач"
  value       = yandex_iam_service_account.jenkins.id
}

output "jenkins_service_account_name" {
  description = "Имя сервисного аккаунта Jenkins для инфраструктурных задач"
  value       = yandex_iam_service_account.jenkins.name
}

output "terraform_service_account_id" {
  description = "Сервисный аккаунт Terraform, которому разрешено управлять федеративными учётными данными"
  value       = var.terraform_service_account_id
}
