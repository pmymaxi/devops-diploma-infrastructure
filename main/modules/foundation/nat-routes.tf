resource "yandex_vpc_route_table" "k8s_nat" {
  name        = "${var.resource_prefix}-k8s-nat-route"
  description = "Default route through NAT instance for Kubernetes subnets"
  network_id  = yandex_vpc_network.diploma.id

  static_route {
    destination_prefix = "0.0.0.0/0"

    next_hop_address = (
      yandex_compute_instance.nat.network_interface[0].ip_address
    )
  }

  labels = merge(local.common_labels, {
    role = "nat-routing"
  })
}
