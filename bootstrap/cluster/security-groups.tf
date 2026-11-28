resource "yandex_vpc_security_group" "admin_ssh" {
  name       = "${var.resource_prefix}-admin-ssh"
  network_id = data.terraform_remote_state.foundation.outputs.vpc_id

  ingress {
    protocol       = var.tcp_protocol
    port           = var.ssh_port
    v4_cidr_blocks = var.admin_cidrs
  }

  egress {
    protocol       = var.any_protocol
    v4_cidr_blocks = [var.public_ipv4_cidr]
  }
}

resource "yandex_vpc_security_group" "master_public" {
  name       = "${var.resource_prefix}-master-public"
  network_id = data.terraform_remote_state.foundation.outputs.vpc_id

  ingress {
    protocol       = var.tcp_protocol
    port           = var.k8s_api_port
    v4_cidr_blocks = var.admin_cidrs
  }

  ingress {
    protocol       = var.tcp_protocol
    port           = var.http_port
    v4_cidr_blocks = [var.public_ipv4_cidr]
  }

  ingress {
    protocol       = var.tcp_protocol
    port           = var.https_port
    v4_cidr_blocks = [var.public_ipv4_cidr]
  }

  egress {
    protocol       = var.any_protocol
    v4_cidr_blocks = [var.public_ipv4_cidr]
  }
}

resource "yandex_vpc_security_group" "traefik_nodeport" {
  name        = "${var.resource_prefix}-traefik-nodeport"
  description = "Allow external HTTP traffic to Traefik NodePort"
  network_id  = data.terraform_remote_state.foundation.outputs.vpc_id

  ingress {
    description    = "Allow HTTP traffic to Traefik NodePort"
    protocol       = var.tcp_protocol
    port           = var.traefik_nodeport
    v4_cidr_blocks = [var.public_ipv4_cidr]
  }
}