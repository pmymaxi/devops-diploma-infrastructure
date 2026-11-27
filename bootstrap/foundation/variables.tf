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

variable "resource_prefix" {
  type        = string
  description = "Prefix for project resources"
}

variable "vpc_cidr" {
  type        = string
  description = "VPC IPv4 CIDR"
}

variable "subnets" {
  description = "Subnets by logical availability-zone key"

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
    error_message = "Each subnet must use a unique availability zone."
  }
}
variable "nat_subnet" {
  description = "Dedicated subnet for NAT and Bastion instance"

  type = object({
    zone = string
    cidr = string
  })

  validation {
    condition = (
      can(cidrnetmask(var.nat_subnet.cidr)) &&
      can(cidrhost(var.nat_subnet.cidr, 1))
    )
    error_message = "NAT subnet must have a valid IPv4 CIDR."
  }
}

variable "nat_admin_cidrs" {
  description = "IPv4 CIDRs allowed to access NAT Bastion over SSH"
  type        = list(string)

  validation {
    condition = (
      length(var.nat_admin_cidrs) > 0 &&
      alltrue([
        for cidr in var.nat_admin_cidrs :
        can(cidrnetmask(cidr))
      ])
    )

    error_message = "nat_admin_cidrs must contain valid IPv4 CIDRs."
  }
}

variable "nat_ssh_public_key_path" {
  description = "Public SSH key for NAT/Bastion instance"
  type        = string

  validation {
    condition     = fileexists(pathexpand(var.nat_ssh_public_key_path))
    error_message = "NAT SSH public key file does not exist."
  }
}

variable "nat_instance" {
  description = "NAT/Bastion instance configuration"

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
    error_message = "NAT instance disk must be at least 8 GB and CPU/RAM must be positive."
  }
}

variable "ycr_puller" {
  description = "Configuration of Kubernetes YCR pull identity"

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
    error_message = "YCR puller must have pull-only permissions."
  }
}

variable "nat_http_port" {
  description = "HTTP port for Kubernetes ingress"
  type        = number
  default     = 80

  validation {
    condition     = var.nat_http_port >= 1 && var.nat_http_port <= 65535
    error_message = "nat_http_port must be between 1 and 65535."
  }
}

variable "nat_http_cidrs" {
  description = "IPv4 CIDRs allowed to access the Kubernetes ingress through NAT"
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
    error_message = "nat_http_cidrs must contain valid IPv4 CIDRs."
  }
}

variable "csi_driver" {
  description = "Configuration of Yandex Cloud CSI Driver identity"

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