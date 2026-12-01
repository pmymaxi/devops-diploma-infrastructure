variable "cloud_id" {
  description = "Идентификатор облака Yandex Cloud из конфигурации Bootstrap"
  type        = string
}

variable "terraform_service_account_id" {
  description = "Идентификатор существующего сервисного аккаунта Terraform из состояния Bootstrap"
  type        = string
}

variable "identity_folder_name" {
  description = "Имя отдельной папки для идентификации Jenkins"
  type        = string
}

variable "identity_folder_description" {
  description = "Описание отдельной папки Jenkins Identity"
  type        = string
}

variable "service_account_name" {
  description = "Имя сервисного аккаунта Jenkins для инфраструктурных задач"
  type        = string
}

variable "service_account_description" {
  description = "Описание сервисного аккаунта Jenkins для инфраструктурных задач"
  type        = string
}

variable "labels" {
  description = "Общие метки ресурсов"
  type        = map(string)
  default     = {}
}

variable "project_folder_id" {
  description = "Идентификатор существующей папки проекта, в которой управляется инфраструктура Kubernetes"
  type        = string
}


variable "kubernetes_jwks_bucket_name" {
  description = "Имя отдельного бакета Kubernetes JWKS из outputs Foundation"
  type        = string
}
