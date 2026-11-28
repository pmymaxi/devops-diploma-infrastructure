locals {
  kubespray_control_plane_nodes = {
    for node_name, instance in yandex_compute_instance.node :
    node_name => {
      hostname   = instance.hostname
      private_ip = instance.network_interface[0].ip_address
    }
    if var.nodes[node_name].is_control_plane
  }

  kubespray_worker_nodes = {
    for node_name, instance in yandex_compute_instance.node :
    node_name => {
      hostname   = instance.hostname
      private_ip = instance.network_interface[0].ip_address
    }
    if !var.nodes[node_name].is_control_plane
  }
}

output "kubespray_inventory" {
  description = "Сформированный inventory Ansible для Kubespray"

  value = templatefile(
    "${path.module}/templates/kubespray-inventory.ini.tftpl",
    {
      control_plane_nodes = local.kubespray_control_plane_nodes
      worker_nodes        = local.kubespray_worker_nodes
      ssh_user            = var.ssh_user
      ssh_private_key_file = trimsuffix(
        pathexpand(var.ssh_public_key_path),
        ".pub"
      )

      bastion_public_ip = data.terraform_remote_state.foundation.outputs.nat_instance_public_ip
      bastion_ssh_user  = data.terraform_remote_state.foundation.outputs.nat_instance_ssh_user
      nat_private_ip    = data.terraform_remote_state.foundation.outputs.nat_instance_private_ip
      vpc_cidr          = data.terraform_remote_state.foundation.outputs.vpc_cidr
    }
  )
}