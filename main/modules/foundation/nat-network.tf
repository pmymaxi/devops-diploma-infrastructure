resource "yandex_vpc_subnet" "nat" {
  name        = "${var.resource_prefix}-subnet-nat"
  description = "Dedicated subnet for NAT and Bastion"

  zone           = var.nat_subnet.zone
  network_id     = yandex_vpc_network.diploma.id
  v4_cidr_blocks = [var.nat_subnet.cidr]

  # Маршрутная таблица намеренно не назначается.
  # Подсеть NAT должна использовать маршрут по умолчанию через Internet Gateway.

  labels = merge(local.common_labels, {
    role = "nat-bastion"
  })
}
