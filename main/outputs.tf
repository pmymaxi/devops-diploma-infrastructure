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


# Идентификатор каталога Yandex Cloud.
output "folder_id" {
  description = "Идентификатор каталога Yandex Cloud."
  value       = module.foundation.folder_id
}

# Метаданные сервисного аккаунта и ключа CSI.
# Закрытая часть ключа хранится в Lockbox.
output "k8s_csi_driver_service_account_id" {
  description = "Идентификатор сервисного аккаунта CSI."
  value       = module.foundation.k8s_csi_driver_service_account_id
}

output "k8s_csi_driver_lockbox_secret_id" {
  description = "Идентификатор секрета Lockbox CSI."
  value       = module.foundation.k8s_csi_driver_lockbox_secret_id
}

output "k8s_csi_driver_key_metadata" {
  description = "Несекретные метаданные ключа CSI."
  value       = module.foundation.k8s_csi_driver_key_metadata
}

# Метаданные сервисного аккаунта и ключа YCR Puller.
output "k8s_ycr_puller_service_account_id" {
  description = "Идентификатор сервисного аккаунта YCR Puller."
  value       = module.foundation.k8s_ycr_puller_service_account_id
}

output "k8s_ycr_puller_lockbox_secret_id" {
  description = "Идентификатор секрета Lockbox YCR Puller."
  value       = module.foundation.k8s_ycr_puller_lockbox_secret_id
}

output "k8s_ycr_puller_key_metadata" {
  description = "Несекретные метаданные ключа YCR Puller."
  value       = module.foundation.k8s_ycr_puller_key_metadata
}


output "jenkins_identity_folder_id" {
  description = "Идентификатор папки Jenkins Identity."
  value       = module.jenkins_identity.folder_id
}

output "jenkins_service_account_id" {
  description = "Идентификатор Jenkins Service Account для WIF."
  value       = module.jenkins_identity.service_account_id
}

output "terraform_service_account_id" {
  description = "Идентификатор Terraform Service Account."
  value       = module.jenkins_identity.terraform_service_account_id
}


output "jenkins_wif_enabled" {
  description = "Показывает, включено ли создание Jenkins Workload Identity Federation."
  value       = module.foundation.jenkins_wif_enabled
}

output "kubernetes_api_tunnel_command" {
  description = "Команды для SSH-туннеля к Kubernetes API через NAT Bastion."

  value = <<-EOT
eval "$(ssh-agent -s)"
ssh-add "${trimsuffix(pathexpand(var.ssh_public_key_path), ".pub")}"
ssh-add -l

ssh -N \
  -o ExitOnForwardFailure=yes \
  -o ServerAliveInterval=30 \
  -o ServerAliveCountMax=3 \
  -o IdentitiesOnly=yes \
  -i "${trimsuffix(pathexpand(var.ssh_public_key_path), ".pub")}" \
  -L 127.0.0.1:16444:127.0.0.1:${var.cluster.k8s_api_port} \
  -J ${module.foundation.nat_instance_ssh_user}@${module.foundation.nat_instance_public_ip} \
  ${var.cluster.ssh_user}@${module.cluster.cluster_nodes["master"].private_ip}
EOT
}