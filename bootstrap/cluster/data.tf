data "yandex_vpc_subnet" "node" {
  for_each = var.nodes

  subnet_id = local.foundation_contract.subnet_ids[
    each.value.subnet_key
  ]
}
