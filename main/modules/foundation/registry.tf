resource "yandex_container_registry" "diploma" {
  name = "devops-diploma-registry"

  labels = local.common_labels
}