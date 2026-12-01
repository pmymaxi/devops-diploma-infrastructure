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
