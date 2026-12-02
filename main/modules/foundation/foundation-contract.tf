variable "jenkins_service_account_id" {
  description = "Идентификатор Jenkins Service Account из модуля jenkins_identity."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.jenkins_service_account_id)) > 0
    error_message = "Необходимо передать идентификатор Jenkins Service Account."
  }
}

locals {
  foundation_contract_payload = {
    vpc_id = yandex_vpc_network.diploma.id

    subnet_ids = {
      for zone, subnet in yandex_vpc_subnet.k8s :
      zone => subnet.id
    }

    k8s_internal_security_group_id = yandex_vpc_security_group.k8s_internal.id
    nat_instance_private_ip        = yandex_compute_instance.nat.network_interface[0].ip_address
    nat_instance_public_ip         = yandex_vpc_address.nat_public.external_ipv4_address[0].address
    nat_instance_ssh_user          = var.nat_instance.username
    vpc_cidr                       = var.vpc_cidr
  }
}

resource "yandex_storage_bucket" "foundation_contract" {
  folder_id     = var.folder_id
  bucket_prefix = "${var.resource_prefix}-foundation-contract-"
  force_destroy = false

  anonymous_access_flags {
    read        = false
    list        = false
    config_read = false
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "yandex_storage_object" "foundation_contract" {
  bucket       = yandex_storage_bucket.foundation_contract.bucket
  key          = "foundation-contract.json"
  content      = jsonencode(local.foundation_contract_payload)
  content_type = "application/json"
}

# Назначается после появления Jenkins Service Account.
# На первом этапе переменная пустая и IAM binding не создаётся.
resource "yandex_storage_bucket_iam_binding" "jenkins_foundation_contract_reader" {
  count = var.jenkins_service_account_id == "" ? 0 : 1

  bucket = yandex_storage_bucket.foundation_contract.bucket
  role   = "storage.viewer"

  members = [
    "serviceAccount:${var.jenkins_service_account_id}"
  ]
}

output "foundation_contract_bucket_name" {
  description = "Закрытый бакет Object Storage с контрактом Foundation"
  value       = yandex_storage_bucket.foundation_contract.bucket
}

output "foundation_contract_object_key" {
  description = "Ключ JSON-объекта контракта Foundation"
  value       = yandex_storage_object.foundation_contract.key
}

output "foundation_contract_s3_uri" {
  description = "S3 URI объекта контракта Foundation"
  value       = "s3://${yandex_storage_bucket.foundation_contract.bucket}/${yandex_storage_object.foundation_contract.key}"
}


# Отдельный бакет для Terraform state кластера Kubernetes.
resource "yandex_storage_bucket" "cluster_state" {
  folder_id     = var.folder_id
  bucket_prefix = "${var.resource_prefix}-cluster-state-"
  force_destroy = false

  anonymous_access_flags {
    read        = false
    list        = false
    config_read = false
  }

  lifecycle {
    prevent_destroy = true
  }
}

# Jenkins получает доступ только к этому выделенному бакету состояния.
resource "yandex_storage_bucket_iam_binding" "jenkins_cluster_state_writer" {
  count = var.jenkins_service_account_id == "" ? 0 : 1

  bucket  = yandex_storage_bucket.cluster_state.bucket
  role    = "storage.editor"
  members = ["serviceAccount:${var.jenkins_service_account_id}"]
}


# Публичная точка доступа JWKS: чтение объектов разрешено, просмотр списка объектов запрещён.
resource "yandex_storage_bucket" "kubernetes_jwks" {
  folder_id     = var.folder_id
  bucket_prefix = "${var.resource_prefix}-kubernetes-jwks-"
  force_destroy = false

  anonymous_access_flags {
    read        = true
    list        = false
    config_read = false
  }

  lifecycle {
    prevent_destroy = true
  }
}

# Jenkins получает ограниченный доступ к основному Terraform State.
variable "main_state_bucket_name" {
  description = "Имя Bootstrap bucket с удалённым Terraform State Main."
  type        = string
}

# Jenkins получает доступ к State Main и файлу блокировки Terraform.
resource "yandex_storage_bucket_iam_binding" "jenkins_main_state_writer" {
  count = var.jenkins_service_account_id == "" ? 0 : 1

  bucket = var.main_state_bucket_name
  role   = "storage.editor"

  members = [
    "serviceAccount:${var.jenkins_service_account_id}"
  ]
}


# Jenkins читает опубликованный JWKS только из выделенного бакета.
resource "yandex_storage_bucket_iam_binding" "jenkins_kubernetes_jwks_reader" {
  bucket = yandex_storage_bucket.kubernetes_jwks.bucket
  role   = "storage.viewer"

  members = [
    "serviceAccount:${var.jenkins_service_account_id}"
  ]
}
