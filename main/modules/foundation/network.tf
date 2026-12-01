locals {
  common_labels = {
    project    = var.resource_prefix
    managed_by = "terraform"
    stage      = "foundation"
  }
}

resource "yandex_vpc_network" "diploma" {
  name        = "${var.resource_prefix}-vpc"
  description = "VPC for DevOps diploma self-hosted Kubernetes"

  labels = local.common_labels
}

resource "yandex_vpc_subnet" "k8s" {
  for_each = var.subnets

  name           = "${var.resource_prefix}-subnet-${each.key}"
  description    = "Kubernetes subnet in ${each.value.zone}"
  zone           = each.value.zone
  network_id     = yandex_vpc_network.diploma.id
  v4_cidr_blocks = [each.value.cidr]

  labels = local.common_labels

  route_table_id = yandex_vpc_route_table.k8s_nat.id
}

resource "yandex_vpc_security_group" "k8s_internal" {
  name        = "${var.resource_prefix}-k8s-internal"
  description = "Internal communication between Kubernetes nodes"
  network_id  = yandex_vpc_network.diploma.id

  labels = local.common_labels

  ingress {
    description    = "Allow internal VPC traffic"
    protocol       = "ANY"
    v4_cidr_blocks = [var.vpc_cidr]
  }

  egress {
    description    = "Allow outbound traffic"
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}