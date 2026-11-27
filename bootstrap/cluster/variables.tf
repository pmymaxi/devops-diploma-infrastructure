variable "resource_prefix" {
  description = "Prefix for cloud resource names"
  type        = string
}

variable "yc_zone" {
  description = "Default Yandex Cloud availability zone"
  type        = string
}

variable "object_storage_endpoint" {
  description = "Yandex Object Storage endpoint"
  type        = string
}

variable "object_storage_bucket" {
  description = "Terraform state bucket"
  type        = string
}

variable "object_storage_region" {
  description = "Object Storage region"
  type        = string
}

variable "foundation_state_key" {
  description = "Foundation Terraform state key"
  type        = string
}

variable "admin_cidrs" {
  type        = list(string)
  description = "Allowed administrator public IPv4 addresses"

  validation {
    condition = (
      length(var.admin_cidrs) > 0 &&
      alltrue([
        for cidr in var.admin_cidrs :
        can(cidrhost(cidr, 0)) && endswith(cidr, "/32")
      ])
    )
    error_message = "Each administrator address must be a valid IPv4 /32 CIDR."
  }
}

variable "public_ipv4_cidr" {
  description = "CIDR allowed for public HTTP/HTTPS access and outbound traffic"
  type        = string

  validation {
    condition     = can(cidrnetmask(var.public_ipv4_cidr))
    error_message = "public_ipv4_cidr must be a valid IPv4 CIDR."
  }
}

variable "ssh_public_key_path" {
  description = "Path to SSH public key"
  type        = string

  validation {
    condition     = fileexists(pathexpand(var.ssh_public_key_path))
    error_message = "SSH public key file does not exist."
  }
}

variable "ssh_user" {
  description = "Linux user for Ansible"
  type        = string
}

variable "ubuntu_image_id" {
  description = "Pinned Ubuntu image ID"
  type        = string
}

variable "compute_platform_id" {
  description = "Compute platform for Kubernetes nodes"
  type        = string
}

variable "boot_disk_type" {
  description = "Boot disk type"
  type        = string
}

variable "nodes" {
  description = "Kubernetes node configuration"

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
    error_message = "Cluster requires one control plane and at least two worker nodes."
  }
}

variable "tcp_protocol" {
  description = "Security group TCP protocol identifier"
  type        = string
}

variable "any_protocol" {
  description = "Security group any-protocol identifier"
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