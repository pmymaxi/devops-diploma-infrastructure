
resource "yandex_iam_service_account" "k8s_ycr_puller" {
  folder_id = var.folder_id

  name = format(
    "%s-%s",
    var.resource_prefix,
    var.ycr_puller.service_account_name_suffix
  )

  description = var.ycr_puller.service_account_description

  labels = merge(local.common_labels, {
    purpose = var.ycr_puller.purpose_label
  })
}

resource "yandex_lockbox_secret" "k8s_ycr_puller" {
  folder_id = var.folder_id

  name = format(
    "%s-%s",
    var.resource_prefix,
    var.ycr_puller.lockbox_secret_name_suffix
  )

  description = var.ycr_puller.lockbox_secret_description

  labels = merge(local.common_labels, {
    purpose = var.ycr_puller.purpose_label
  })
}

resource "yandex_container_registry_iam_binding" "k8s_ycr_puller" {
  registry_id = yandex_container_registry.diploma.id
  role        = var.ycr_puller.registry_role

  members = toset([
    "serviceAccount:${yandex_iam_service_account.k8s_ycr_puller.id}"
  ])
}

resource "yandex_iam_service_account_key" "k8s_ycr_puller" {
  service_account_id = yandex_iam_service_account.k8s_ycr_puller.id

  description   = var.ycr_puller.key_description
  key_algorithm = var.ycr_puller.key_algorithm
  format        = var.ycr_puller.key_format

  output_to_lockbox {
    secret_id = yandex_lockbox_secret.k8s_ycr_puller.id

    entry_for_private_key = var.ycr_puller.private_key_entry
  }
}

