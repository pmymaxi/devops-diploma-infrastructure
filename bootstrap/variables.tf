variable "cloud_id" {
  type        = string
  description = "https://cloud.yandex.ru/docs/resource-manager/operations/cloud/get-id"
}

variable "folder_id" {
  type        = string
  description = "https://cloud.yandex.ru/docs/resource-manager/operations/folder/get-id"
}

variable "default_zone" {
  type        = string
  description = "https://cloud.yandex.ru/docs/overview/concepts/geo-scope"
}

variable "bucket_name" {
  description = "Globally unique name for the private Terraform state bucket. Use lowercase letters, digits and hyphens."
  type        = string

  validation {
    condition     = length(var.bucket_name) >= 3 && length(var.bucket_name) <= 63 && can(regex("^[a-z0-9][a-z0-9-]*[a-z0-9]$", var.bucket_name))
    error_message = "bucket_name must be 3-63 characters, start and end with a lowercase letter or digit, and contain only lowercase letters, digits and hyphens."
  }
}

variable "service_account_name" {
  description = "Name of the service account used by the main Terraform configurations."
  type        = string
  default     = "sa-terraform-diploma"
}

variable "operator_subject" {
  description = "Optional IAM subject allowed to impersonate the Terraform service account, for example userAccount:<USER_ID>. Leave empty to configure impersonation later."
  type        = string
  default     = ""
}

variable "terraform_roles" {
  description = "Folder-level roles granted to the Terraform service account."
  type        = set(string)
}