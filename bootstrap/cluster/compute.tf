resource "yandex_compute_instance" "node" {
  for_each = var.nodes

  name     = "${var.resource_prefix}-${each.key}"
  hostname = each.key

  platform_id = var.compute_platform_id

  zone = data.yandex_vpc_subnet.node[each.key].zone

  allow_stopping_for_update = each.value.allow_stop_update

  resources {
    cores         = each.value.cores
    memory        = each.value.memory_gb
    core_fraction = each.value.core_fraction
  }

  boot_disk {
    auto_delete = true

    initialize_params {
      image_id = var.ubuntu_image_id
      size     = each.value.boot_disk_size_gb
      type     = var.boot_disk_type
    }
  }

  scheduling_policy {
    preemptible = each.value.preemptible
  }

  network_interface {
    subnet_id = data.yandex_vpc_subnet.node[each.key].id

    nat = each.value.public_ip

    security_group_ids = toset(concat(
      [
        data.terraform_remote_state.foundation.outputs.k8s_internal_security_group_id,
        yandex_vpc_security_group.admin_ssh.id
      ],
      each.value.is_control_plane
      ? [yandex_vpc_security_group.master_public.id]
      : [yandex_vpc_security_group.traefik_nodeport.id]
    ))
  }

  metadata = {
    ssh-keys = "${var.ssh_user}:${trimspace(file(pathexpand(var.ssh_public_key_path)))}"
  }

  # CSI manages dynamic secondary disk attachments.
  lifecycle {
    ignore_changes = [
      secondary_disk,
      labels["yandex.cloud/public-csi"]
    ]
  }
}
