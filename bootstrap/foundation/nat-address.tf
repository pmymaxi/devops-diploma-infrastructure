resource "yandex_vpc_address" "nat_public" {
  deletion_protection = true

  external_ipv4_address {
    zone_id = var.nat_subnet.zone
  }
}