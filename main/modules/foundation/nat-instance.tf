locals {
  nat_cloud_config = "#cloud-config\n${yamlencode({
    ssh_pwauth   = false
    disable_root = true

    users = [
      {
        name        = var.nat_instance.username
        groups      = ["sudo"]
        shell       = "/bin/bash"
        sudo        = "ALL=(ALL) NOPASSWD:ALL"
        lock_passwd = true
        ssh_authorized_keys = [
          trimspace(file(pathexpand(var.nat_ssh_public_key_path)))
        ]
      }
    ]
  })}"
}

resource "yandex_compute_instance" "nat" {
  name        = var.nat_instance.name
  hostname    = var.nat_instance.hostname
  platform_id = var.nat_instance.platform_id
  zone        = var.nat_subnet.zone

  allow_stopping_for_update = var.nat_instance.allow_stopping_for_update

  resources {
    cores         = var.nat_instance.cores
    memory        = var.nat_instance.memory_gb
    core_fraction = var.nat_instance.core_fraction
  }

  boot_disk {
    auto_delete = true

    initialize_params {
      image_id = var.nat_instance.image_id
      size     = var.nat_instance.disk_size_gb
      type     = var.nat_instance.disk_type
    }
  }

  network_interface {
    subnet_id = yandex_vpc_subnet.nat.id

    nat            = var.nat_instance.public_ip
    nat_ip_address = yandex_vpc_address.nat_public.external_ipv4_address[0].address

    security_group_ids = [
      yandex_vpc_security_group.k8s_internal.id,
      yandex_vpc_security_group.nat_bastion.id
    ]
  }

  scheduling_policy {
    preemptible = var.nat_instance.preemptible
  }

  metadata = {
    user-data          = local.nat_cloud_config
    serial-port-enable = "1"
  }

  labels = merge(local.common_labels, {
    role = "nat-bastion"
    pipeline-test = "20261216"
  })
}
