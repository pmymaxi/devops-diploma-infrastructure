variable "resource_prefix" {
  description = "Префикс имён облачных ресурсов"
  type        = string
}

variable "yc_zone" {
  description = "Зона доступности Yandex Cloud по умолчанию"
  type        = string
}

variable "object_storage_endpoint" {
  description = "Конечная точка Yandex Object Storage"
  type        = string
}

variable "object_storage_bucket" {
  description = "Имя бакета для хранения Terraform State"
  type        = string
}

variable "object_storage_region" {
  description = "Регион Object Storage"
  type        = string
}

variable "admin_cidrs" {
  type        = list(string)
  description = "Публичные IPv4-адреса администраторов, которым разрешён доступ"

  validation {
    condition = (
      length(var.admin_cidrs) > 0 &&
      alltrue([
        for cidr in var.admin_cidrs :
        can(cidrhost(cidr, 0)) && endswith(cidr, "/32")
      ])
    )
    error_message = "Каждый адрес администратора должен быть указан как корректный IPv4 CIDR с маской /32."
  }
}

variable "public_ipv4_cidr" {
  description = "Диапазон CIDR, разрешённый для публичного HTTP/HTTPS-доступа и исходящего трафика"
  type        = string

  validation {
    condition     = can(cidrnetmask(var.public_ipv4_cidr))
    error_message = "Переменная public_ipv4_cidr должна содержать корректный диапазон IPv4 в формате CIDR."
  }
}

variable "ssh_public_key_path" {
  description = "Путь к открытому SSH-ключу"
  type        = string

  validation {
    condition     = fileexists(pathexpand(var.ssh_public_key_path))
    error_message = "Файл открытого SSH-ключа не существует."
  }
}

variable "ssh_user" {
  description = "Имя пользователя Linux для Ansible"
  type        = string
}

variable "ubuntu_image_id" {
  description = "Фиксированный идентификатор образа Ubuntu"
  type        = string
}

variable "compute_platform_id" {
  description = "Платформа вычислительных ресурсов для узлов Kubernetes"
  type        = string
}

variable "boot_disk_type" {
  description = "Тип загрузочного диска"
  type        = string
}

variable "nodes" {
  description = "Параметры конфигурации узлов Kubernetes"

  type = map(object({
    subnet_key        = string
    cores             = number
    memory_gb         = number
    core_fraction     = number
    boot_disk_size_gb = number
    public_ip         = bool
    is_control_plane  = bool
    preemptible       = bool
    allow_stop_update = bool
  }))

  validation {
    condition = (
      length(var.nodes) >= 3 &&
      length([
        for node in values(var.nodes) : node
        if node.is_control_plane
      ]) == 1 &&
      length([
        for node in values(var.nodes) : node
        if !node.is_control_plane
      ]) >= 2
    )
    error_message = "Кластер должен содержать один узел Control Plane и не менее двух рабочих узлов."
  }
}

variable "tcp_protocol" {
  description = "Идентификатор TCP-протокола для группы безопасности"
  type        = string
}

variable "any_protocol" {
  description = "Идентификатор протокола ANY для группы безопасности"
  type        = string
}

variable "ssh_port" {
  type = number
}

variable "k8s_api_port" {
  type = number
}

variable "http_port" {
  type = number
}

variable "https_port" {
  type = number
}
variable "traefik_nodeport" {
  description = "NodePort HTTP-сервиса Traefik"
  type        = number

  validation {
    condition     = var.traefik_nodeport >= 1 && var.traefik_nodeport <= 65535
    error_message = "Переменная traefik_nodeport должна находиться в диапазоне от 1 до 65535."
  }
}


variable "foundation_contract_json" {
  description = "JSON Foundation Contract, загруженный из отдельного закрытого Object Storage bucket."
  type        = string
  nullable    = false
}
