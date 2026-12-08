variable "cloud_id" {
  description = "Идентификатор облака Yandex Cloud."
  type        = string
}

variable "folder_id" {
  description = "Идентификатор рабочего каталога Yandex Cloud."
  type        = string
}

variable "admin_cidrs" {
  description = "CIDR администраторов для доступа к Kubernetes."
  type        = list(string)
}

variable "ssh_public_key_path" {
  description = "Путь к открытому SSH-ключу для узлов Kubernetes."
  type        = string
}

variable "foundation" {
  description = "Параметры модуля Foundation."
  type        = any
}

variable "cluster" {
  description = "Параметры модуля Kubernetes Cluster."
  type        = any
}


variable "terraform_service_account_id" {
  description = "Идентификатор существующего Terraform Service Account из Bootstrap."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.terraform_service_account_id)) > 0
    error_message = "Необходимо передать terraform_service_account_id из Bootstrap."
  }
}

variable "enable_jenkins_wif" {
  description = "Включает создание Kubernetes JWKS object и Jenkins Workload Identity Federation. Для первого этапа чистого развёртывания устанавливается false."
  type        = bool
  default     = true
  nullable    = false
}

variable "jenkins_identity" {
  description = "Параметры Jenkins Identity."
  type = object({
    identity_folder_name        = string
    identity_folder_description = string
    service_account_name        = string
    service_account_description = string
    labels                      = map(string)
  })
}

# Включается только отдельным сценарием полного уничтожения проекта.
variable "destroy_mode" {
  description = "Разрешает удаление защищённых ресурсов Main."
  type        = bool
  default     = false
  nullable    = false
}
