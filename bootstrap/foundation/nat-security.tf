resource "yandex_vpc_security_group" "nat_bastion" {
  name        = "${var.resource_prefix}-nat-bastion"
  description = "SSH and HTTP access to NAT and Kubernetes ingress"
  network_id  = yandex_vpc_network.diploma.id

  labels = merge(local.common_labels, {
    role = "nat-bastion"
  })

  ingress {
    description    = "SSH from trusted administrators"
    protocol       = "TCP"
    port           = 22
    v4_cidr_blocks = var.nat_admin_cidrs
  }

  ingress {
    description    = "Public HTTP access to Kubernetes ingress"
    protocol       = "TCP"
    port           = var.nat_http_port
    v4_cidr_blocks = var.nat_http_cidrs
  }

  egress {
    description    = "Outbound traffic"
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}