output "vpc_id" {
  description = "VPC network ID"
  value       = yandex_vpc_network.diploma.id
}

output "subnet_ids" {
  description = "Subnet IDs by availability zone"
  value = {
    for zone, subnet in yandex_vpc_subnet.k8s :
    zone => subnet.id
  }
}

output "subnet_cidrs" {
  description = "Subnet CIDRs"
  value = {
    for zone, subnet in var.subnets :
    zone => subnet.cidr
  }
}

output "k8s_internal_security_group_id" {
  description = "Internal Kubernetes security group ID"
  value       = yandex_vpc_security_group.k8s_internal.id
}

output "container_registry_id" {
  description = "Yandex Container Registry ID"
  value       = yandex_container_registry.diploma.id
}

output "container_registry_endpoint" {
  description = "Docker registry endpoint"
  value       = "cr.yandex/${yandex_container_registry.diploma.id}"
}

output "nat_subnet_id" {
  description = "Dedicated NAT subnet ID"
  value       = yandex_vpc_subnet.nat.id
}

output "nat_subnet_cidr" {
  description = "Dedicated NAT subnet CIDR"
  value       = var.nat_subnet.cidr
}

output "nat_instance_id" {
  description = "NAT/Bastion VM ID"
  value       = yandex_compute_instance.nat.id
}

output "nat_instance_private_ip" {
  description = "NAT/Bastion private IPv4 address"
  value       = yandex_compute_instance.nat.network_interface[0].ip_address
}

output "nat_instance_public_ip" {
  description = "Static NAT/Bastion public IPv4 address"
  value       = yandex_vpc_address.nat_public.external_ipv4_address[0].address
}

output "nat_bastion_security_group_id" {
  description = "NAT/Bastion Security Group ID"
  value       = yandex_vpc_security_group.nat_bastion.id
}

output "k8s_nat_route_table_id" {
  description = "Kubernetes NAT route table ID"
  value       = yandex_vpc_route_table.k8s_nat.id
}

output "nat_instance_ssh_user" {
  description = "SSH username configured on the NAT Bastion instance"
  value       = var.nat_instance.username
}

output "vpc_cidr" {
  description = "VPC IPv4 CIDR"
  value       = var.vpc_cidr
}
output "folder_id" {
  description = "Yandex Cloud folder ID"
  value       = var.folder_id
}
