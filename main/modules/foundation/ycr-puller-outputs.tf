output "k8s_ycr_puller_service_account_id" {
  description = "Идентификатор сервисного аккаунта, используемого Kubernetes для загрузки образов"
  value       = yandex_iam_service_account.k8s_ycr_puller.id
}

output "k8s_ycr_puller_lockbox_secret_id" {
  description = "Секрет Lockbox, содержащий закрытую часть авторизованного ключа"
  value       = yandex_lockbox_secret.k8s_ycr_puller.id
}

# Здесь передаются только открытые метаданные. Закрытый ключ хранится в Lockbox.
output "k8s_ycr_puller_key_metadata" {
  description = "Несекретные метаданные, необходимые для восстановления JSON авторизованного ключа"
  value = {
    id                 = yandex_iam_service_account_key.k8s_ycr_puller.id
    service_account_id = yandex_iam_service_account_key.k8s_ycr_puller.service_account_id
    created_at         = yandex_iam_service_account_key.k8s_ycr_puller.created_at
    key_algorithm      = yandex_iam_service_account_key.k8s_ycr_puller.key_algorithm
    public_key         = yandex_iam_service_account_key.k8s_ycr_puller.public_key
  }
}
