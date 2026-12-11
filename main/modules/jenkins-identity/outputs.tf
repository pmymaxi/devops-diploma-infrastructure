output "folder_id" {
  description = "Идентификатор отдельной папки Jenkins Identity."
  value       = var.identity_folder_id
}

output "service_account_id" {
  description = "Идентификатор Jenkins Service Account."
  value       = yandex_iam_service_account.jenkins.id
}

output "service_account_name" {
  description = "Имя Jenkins Service Account."
  value       = yandex_iam_service_account.jenkins.name
}

output "terraform_service_account_id" {
  description = "Идентификатор Terraform Service Account."
  value       = var.terraform_service_account_id
}
