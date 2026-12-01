output "vpc_id" {
  description = "Идентификатор основной VPC."
  value       = module.foundation.vpc_id
}

output "subnet_ids" {
  description = "Идентификаторы Kubernetes-подсетей."
  value       = module.foundation.subnet_ids
}

output "container_registry_id" {
  description = "Идентификатор Yandex Container Registry."
  value       = module.foundation.container_registry_id
}

output "container_registry_endpoint" {
  description = "Endpoint Yandex Container Registry."
  value       = module.foundation.container_registry_endpoint
}

output "nat_instance_public_ip" {
  description = "Публичный адрес NAT/Bastion."
  value       = module.foundation.nat_instance_public_ip
}

output "cluster_nodes" {
  description = "Созданные узлы Kubernetes."
  value       = module.cluster.cluster_nodes
}

output "cluster_access" {
  description = "Параметры подключения к Kubernetes-узлам."
  value       = module.cluster.cluster_access
}

output "ssh_commands" {
  description = "Команды SSH для подключения к Kubernetes-узлам."
  value       = module.cluster.ssh_commands
}

output "kubespray_inventory" {
  description = "Сформированный Ansible inventory."
  value       = module.cluster.kubespray_inventory
}

output "kubernetes_jwks_url" {
  description = "Публичный URL JWKS Kubernetes."
  value       = module.foundation.kubernetes_jwks_url
}

output "jenkins_wif_federation_id" {
  description = "Идентификатор Jenkins WIF Federation."
  value       = module.foundation.jenkins_wif_federation_id
}
