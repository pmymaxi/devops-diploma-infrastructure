variable "cloud_id" {
  description = "Идентификатор облака Yandex Cloud."
  type        = string
  nullable    = false
}

variable "project_folder_id" {
  description = "Идентификатор основной папки проекта."
  type        = string
  nullable    = false
}

variable "terraform_service_account_id" {
  description = "Идентификатор существующего Terraform Service Account из Bootstrap."
  type        = string
  nullable    = false
}

variable "identity_folder_name" {
  description = "Имя отдельной папки Jenkins Identity."
  type        = string
  nullable    = false
}

variable "identity_folder_description" {
  description = "Описание папки Jenkins Identity."
  type        = string
  nullable    = false
}

variable "service_account_name" {
  description = "Имя Jenkins Service Account."
  type        = string
  nullable    = false
}

variable "service_account_description" {
  description = "Описание Jenkins Service Account."
  type        = string
  nullable    = false
}

variable "labels" {
  description = "Дополнительные метки ресурсов Jenkins Identity."
  type        = map(string)
  default     = {}
}
