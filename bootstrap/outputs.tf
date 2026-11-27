output "terraform_service_account_id" {
  description = "ID of the service account used by the main Terraform configurations."
  value       = yandex_iam_service_account.terraform.id
}

output "terraform_service_account_name" {
  description = "Name of the Terraform service account."
  value       = yandex_iam_service_account.terraform.name
}

output "state_bucket_name" {
  description = "Name of the private Object Storage bucket for remote Terraform state."
  value       = yandex_storage_bucket.terraform_state.bucket
}

output "foundation_backend_key" {
  description = "Recommended S3 backend key for the persistent foundation state."
  value       = "foundation/terraform.tfstate"
}

output "cluster_backend_key" {
  description = "Recommended S3 backend key for the disposable Kubernetes cluster state."
  value       = "cluster/terraform.tfstate"
}
