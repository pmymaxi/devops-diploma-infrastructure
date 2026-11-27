output "cluster_nodes" {
  description = "Kubernetes node information"

  value = {
    for node_name, instance in yandex_compute_instance.node :
    node_name => {
      id               = instance.id
      hostname         = instance.hostname
      zone             = instance.zone
      private_ip       = instance.network_interface[0].ip_address
      public_ip        = instance.network_interface[0].nat_ip_address
      fqdn             = instance.fqdn
      is_control_plane = var.nodes[node_name].is_control_plane
    }
  }
}

output "cluster_access" {
  description = "SSH connection settings for Ansible and Bastion"

  value = {
    ssh_user             = var.ssh_user
    ssh_private_key_file = trimsuffix(pathexpand(var.ssh_public_key_path), ".pub")
    bastion_ssh_user     = data.terraform_remote_state.foundation.outputs.nat_instance_ssh_user
    bastion_public_ip    = data.terraform_remote_state.foundation.outputs.nat_instance_public_ip
  }
}

output "ssh_commands" {
  description = "SSH commands for Kubernetes nodes through NAT Bastion"

  value = {
    for node_name, instance in yandex_compute_instance.node :
    node_name => format(
      "ssh -o IdentitiesOnly=yes -i %s -J %s@%s %s@%s",
      trimsuffix(pathexpand(var.ssh_public_key_path), ".pub"),
      data.terraform_remote_state.foundation.outputs.nat_instance_ssh_user,
      data.terraform_remote_state.foundation.outputs.nat_instance_public_ip,
      var.ssh_user,
      instance.network_interface[0].ip_address
    )
  }
}