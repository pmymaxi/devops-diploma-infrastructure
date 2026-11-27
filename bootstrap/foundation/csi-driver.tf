resource "yandex_iam_service_account" "k8s_csi_driver" {
  folder_id = var.folder_id

  name = format(
    "%s-%s",
    var.resource_prefix,
    var.csi_driver.service_account_name_suffix
  )

  description = var.csi_driver.service_account_description

  labels = merge(local.common_labels, {
    purpose = var.csi_driver.purpose_label
  })
}

resource "yandex_lockbox_secret" "k8s_csi_driver" {
  folder_id = var.folder_id

  name = format(
    "%s-%s",
    var.resource_prefix,
    var.csi_driver.lockbox_secret_name_suffix
  )

  description = var.csi_driver.lockbox_secret_description

  labels = merge(local.common_labels, {
    purpose = var.csi_driver.purpose_label
  })
}

resource "yandex_resourcemanager_folder_iam_member" "k8s_csi_driver" {
  folder_id = var.folder_id

  role = var.csi_driver.folder_role

  member = format(
    "serviceAccount:%s",
    yandex_iam_service_account.k8s_csi_driver.id
  )
}

resource "yandex_iam_service_account_key" "k8s_csi_driver" {
  service_account_id = yandex_iam_service_account.k8s_csi_driver.id

  description   = var.csi_driver.key_description
  key_algorithm = var.csi_driver.key_algorithm
  format        = var.csi_driver.key_format

  output_to_lockbox {
    secret_id = yandex_lockbox_secret.k8s_csi_driver.id

    entry_for_private_key = var.csi_driver.private_key_entry
  }
}