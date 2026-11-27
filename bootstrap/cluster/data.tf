data "yandex_vpc_subnet" "node" {
  for_each = var.nodes

  subnet_id = data.terraform_remote_state.foundation.outputs.subnet_ids[
    each.value.subnet_key
  ]
}
