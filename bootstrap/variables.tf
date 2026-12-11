variable "cloud_id" {
  type        = string
  description = "Идентификатор облака Yandex Cloud. Документация: https://cloud.yandex.ru/docs/resource-manager/operations/cloud/get-id"
}

variable "folder_id" {
  type        = string
  description = "Идентификатор каталога Yandex Cloud. Документация: https://cloud.yandex.ru/docs/resource-manager/operations/folder/get-id"
}

variable "default_zone" {
  type        = string
  description = "Зона доступности Yandex Cloud по умолчанию. Документация: https://cloud.yandex.ru/docs/overview/concepts/geo-scope"
}

variable "bucket_name" {
  description = "Глобально уникальное имя закрытого бакета для Terraform State. Используйте строчные латинские буквы, цифры и дефисы."
  type        = string

  validation {
    condition     = length(var.bucket_name) >= 3 && length(var.bucket_name) <= 63 && can(regex("^[a-z0-9][a-z0-9-]*[a-z0-9]$", var.bucket_name))
    error_message = "Имя bucket_name должно содержать от 3 до 63 символов, начинаться и заканчиваться строчной латинской буквой или цифрой и включать только строчные латинские буквы, цифры и дефисы."
  }
}

variable "service_account_name" {
  description = "Имя сервисного аккаунта, используемого основными конфигурациями Terraform."
  type        = string
  default     = "sa-terraform-diploma"
}

variable "operator_subject" {
  description = "Необязательный субъект IAM, которому разрешено выполнять impersonation сервисного аккаунта Terraform, например userAccount:<USER_ID>. Оставьте поле пустым, чтобы настроить impersonation позднее."
  type        = string
  default     = ""
}

variable "terraform_roles" {
  description = "Роли на уровне каталога, назначаемые сервисному аккаунту Terraform."
  type        = set(string)
}

variable "jenkins_identity_folder_name" {
  description = "Имя отдельного каталога Jenkins Identity."
  type        = string
  nullable    = false
}

variable "jenkins_identity_folder_description" {
  description = "Описание отдельного каталога Jenkins Identity."
  type        = string
  nullable    = false
}

variable "jenkins_identity_folder_labels" {
  description = "Метки отдельного каталога Jenkins Identity."
  type        = map(string)
  default     = {}
}


variable "destroy_mode" {
  description = "Временный режим полного удаления Bootstrap и его State bucket."
  type        = bool
  default     = false
  nullable    = false
}
