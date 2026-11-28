output "vpc_id" {
  description = "Идентификатор сети VPC"
  value       = yandex_vpc_network.diploma.id
}

output "subnet_ids" {
  description = "Идентификаторы подсетей по зонам доступности"
  value = {
    for zone, subnet in yandex_vpc_subnet.k8s :
    zone => subnet.id
  }
}

output "subnet_cidrs" {
  description = "Диапазоны адресов подсетей в формате CIDR"
  value = {
    for zone, subnet in var.subnets :
    zone => subnet.cidr
  }
}

output "k8s_internal_security_group_id" {
  description = "Идентификатор группы безопасности для внутреннего взаимодействия узлов Kubernetes"
  value       = yandex_vpc_security_group.k8s_internal.id
}

output "container_registry_id" {
  description = "Идентификатор реестра Yandex Container Registry"
  value       = yandex_container_registry.diploma.id
}

output "container_registry_endpoint" {
  description = "Адрес реестра Docker"
  value       = "cr.yandex/${yandex_container_registry.diploma.id}"
}

output "nat_subnet_id" {
  description = "Идентификатор выделенной подсети NAT"
  value       = yandex_vpc_subnet.nat.id
}

output "nat_subnet_cidr" {
  description = "Диапазон адресов выделенной подсети NAT в формате CIDR"
  value       = var.nat_subnet.cidr
}

output "nat_instance_id" {
  description = "Идентификатор виртуальной машины NAT/Bastion"
  value       = yandex_compute_instance.nat.id
}

output "nat_instance_private_ip" {
  description = "Внутренний IPv4-адрес NAT/Bastion"
  value       = yandex_compute_instance.nat.network_interface[0].ip_address
}

output "nat_instance_public_ip" {
  description = "Статический публичный IPv4-адрес NAT/Bastion"
  value       = yandex_vpc_address.nat_public.external_ipv4_address[0].address
}

output "nat_bastion_security_group_id" {
  description = "Идентификатор группы безопасности NAT/Bastion"
  value       = yandex_vpc_security_group.nat_bastion.id
}

output "k8s_nat_route_table_id" {
  description = "Идентификатор таблицы маршрутизации NAT для Kubernetes"
  value       = yandex_vpc_route_table.k8s_nat.id
}

output "nat_instance_ssh_user" {
  description = "Имя пользователя SSH, настроенное на NAT Bastion"
  value       = var.nat_instance.username
}

output "vpc_cidr" {
  description = "Диапазон IPv4-адресов сети VPC в формате CIDR"
  value       = var.vpc_cidr
}
output "folder_id" {
  description = "Идентификатор каталога Yandex Cloud"
  value       = var.folder_id
}
