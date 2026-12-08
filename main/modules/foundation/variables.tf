variable "cloud_id" {
  type        = string
  description = "Идентификатор облака в Yandex Cloud. Документация: https://cloud.yandex.ru/docs/resource-manager/operations/cloud/get-id"
}

variable "folder_id" {
  type        = string
  description = "Идентификатор каталога в Yandex Cloud. Документация: https://cloud.yandex.ru/docs/resource-manager/operations/folder/get-id"
}

variable "default_zone" {
  type        = string
  description = "Зона доступности Yandex Cloud по умолчанию. Документация: https://cloud.yandex.ru/docs/overview/concepts/geo-scope"
}

variable "resource_prefix" {
  type        = string
  description = "Префикс имён ресурсов проекта"
}

variable "vpc_cidr" {
  type        = string
  description = "Диапазон IPv4-адресов VPC в формате CIDR"
}

variable "subnets" {
  description = "Подсети, сгруппированные по логическим идентификаторам зон доступности"

  type = map(object({
    zone = string
    cidr = string
  }))

  validation {
    condition = (
      length(distinct([
        for subnet in values(var.subnets) : subnet.zone
      ])) == length(var.subnets)
    )
    error_message = "Каждая подсеть должна находиться в отдельной зоне доступности."
  }
}
variable "nat_subnet" {
  description = "Выделенная подсеть для NAT-инстанса и Bastion"

  type = object({
    zone = string
    cidr = string
  })

  validation {
    condition = (
      can(cidrnetmask(var.nat_subnet.cidr)) &&
      can(cidrhost(var.nat_subnet.cidr, 1))
    )
    error_message = "Для подсети NAT необходимо указать корректный диапазон IPv4 в формате CIDR."
  }
}

variable "nat_admin_cidrs" {
  description = "Диапазоны IPv4-адресов, которым разрешён SSH-доступ к NAT Bastion"
  type        = list(string)

  validation {
    condition = (
      length(var.nat_admin_cidrs) > 0 &&
      alltrue([
        for cidr in var.nat_admin_cidrs :
        can(cidrnetmask(cidr))
      ])
    )

    error_message = "Переменная nat_admin_cidrs должна содержать корректные диапазоны IPv4 в формате CIDR."
  }
}

variable "nat_ssh_public_key_path" {
  description = "Путь к открытому SSH-ключу для NAT-инстанса и Bastion"
  type        = string

  validation {
    condition     = fileexists(pathexpand(var.nat_ssh_public_key_path))
    error_message = "Файл открытого SSH-ключа для NAT не существует."
  }
}

variable "nat_instance" {
  description = "Параметры конфигурации NAT-инстанса и Bastion"

  type = object({
    name                      = string
    hostname                  = string
    username                  = string
    image_id                  = string
    platform_id               = string
    cores                     = number
    memory_gb                 = number
    core_fraction             = number
    disk_size_gb              = number
    disk_type                 = string
    preemptible               = bool
    public_ip                 = bool
    allow_stopping_for_update = bool
  })

  validation {
    condition = (
      var.nat_instance.disk_size_gb >= 8 &&
      var.nat_instance.cores > 0 &&
      var.nat_instance.memory_gb > 0
    )
    error_message = "Размер диска NAT-инстанса должен быть не менее 8 ГБ, а значения CPU и RAM — больше нуля."
  }
}

variable "ycr_puller" {
  description = "Параметры учётной записи Kubernetes для загрузки образов из Yandex Container Registry"

  type = object({
    service_account_name_suffix = string
    service_account_description = string

    lockbox_secret_name_suffix = string
    lockbox_secret_description = string

    purpose_label = string

    registry_role = string

    key_description = string
    key_algorithm   = string
    key_format      = string

    private_key_entry = string
  })

  validation {
    condition = (
      var.ycr_puller.registry_role ==
      "container-registry.images.puller"
    )
    error_message = "Учётной записи YCR разрешена только загрузка образов. Другие права не допускаются."
  }
}

variable "nat_http_port" {
  description = "HTTP-порт для входящего трафика Kubernetes"
  type        = number
  default     = 80

  validation {
    condition     = var.nat_http_port >= 1 && var.nat_http_port <= 65535
    error_message = "Значение nat_http_port должно находиться в диапазоне от 1 до 65535."
  }
}

variable "nat_http_cidrs" {
  description = "Диапазоны IPv4-адресов, которым разрешён доступ к входящему HTTP-трафику Kubernetes через NAT"
  type        = list(string)
  default     = ["0.0.0.0/0"]

  validation {
    condition = (
      length(var.nat_http_cidrs) > 0 &&
      alltrue([
        for cidr in var.nat_http_cidrs :
        can(cidrnetmask(cidr))
      ])
    )
    error_message = "Переменная nat_http_cidrs должна содержать корректные диапазоны IPv4 в формате CIDR."
  }
}

variable "csi_driver" {
  description = "Параметры учётной записи для драйвера Yandex Cloud CSI"

  type = object({
    service_account_name_suffix = string
    service_account_description = string

    lockbox_secret_name_suffix = string
    lockbox_secret_description = string

    purpose_label = string
    folder_role   = string

    key_description = string
    key_algorithm   = string
    key_format      = string

    private_key_entry = string
  })
}

variable "object_storage_endpoint" {
  description = "HTTPS endpoint Object Storage, используемый terraform.sh для S3 backend."
  type        = string

  validation {
    condition     = can(regex("^https://[A-Za-z0-9.-]+(:[0-9]+)?$", var.object_storage_endpoint))
    error_message = "object_storage_endpoint должен быть корректным HTTPS endpoint."
  }
}


variable "kubernetes_oidc_issuer" {
  description = "URL издателя OIDC, объявленный API-сервером self-hosted Kubernetes."
  type        = string
  nullable    = false
}


variable "kubernetes_oidc_audience" {
  description = "Аудитория, указываемая в проецируемых токенах Kubernetes ServiceAccount."
  type        = string
  nullable    = false
}


variable "kubernetes_jenkins_namespace" {
  description = "Namespace с отдельным ServiceAccount Jenkins для инфраструктурных задач."
  type        = string
  nullable    = false
}


variable "kubernetes_jenkins_service_account_name" {
  description = "Отдельный Kubernetes ServiceAccount для инфраструктурных агентов Jenkins."
  type        = string
  nullable    = false
}


variable "enable_jenkins_wif" {
  description = "Включает публикацию JWKS и создание Jenkins Workload Identity Federation."
  type        = bool
  nullable    = false
}


variable "kubernetes_jwks_object_key" {
  description = "Ключ объекта для публикации JWKS Kubernetes OIDC."
  type        = string
  nullable    = false
}

# Разрешение удаления бакетов и публичного IP в специальном режиме.
variable "destroy_mode" {
  description = "Разрешает удаление защищённых ресурсов Foundation."
  type        = bool
  default     = false
  nullable    = false
}
