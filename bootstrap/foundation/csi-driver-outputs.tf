output "k8s_csi_driver_service_account_id" {
  description = "Идентификатор сервисного аккаунта драйвера Yandex Cloud CSI"
  value       = yandex_iam_service_account.k8s_csi_driver.id
}

output "k8s_csi_driver_lockbox_secret_id" {
  description = "Идентификатор секрета Lockbox с закрытым ключом драйвера CSI"
  value       = yandex_lockbox_secret.k8s_csi_driver.id
}

output "k8s_csi_driver_key_metadata" {
  description = "Несекретные метаданные авторизованного ключа драйвера CSI"

  value = {
    id                 = yandex_iam_service_account_key.k8s_csi_driver.id
    service_account_id = yandex_iam_service_account_key.k8s_csi_driver.service_account_id
    created_at         = yandex_iam_service_account_key.k8s_csi_driver.created_at
    key_algorithm      = yandex_iam_service_account_key.k8s_csi_driver.key_algorithm
    public_key         = yandex_iam_service_account_key.k8s_csi_driver.public_key
  }
}