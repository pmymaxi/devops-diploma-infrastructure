output "k8s_ycr_puller_service_account_id" {
  description = "Service Account ID used by Kubernetes to pull images"
  value       = yandex_iam_service_account.k8s_ycr_puller.id
}

output "k8s_ycr_puller_lockbox_secret_id" {
  description = "Lockbox secret containing the authorized key private part"
  value       = yandex_lockbox_secret.k8s_ycr_puller.id
}

# Public metadata only. The private key is stored in Lockbox.
output "k8s_ycr_puller_key_metadata" {
  description = "Non-sensitive metadata required to reconstruct the authorized key JSON"
  value = {
    id                 = yandex_iam_service_account_key.k8s_ycr_puller.id
    service_account_id = yandex_iam_service_account_key.k8s_ycr_puller.service_account_id
    created_at         = yandex_iam_service_account_key.k8s_ycr_puller.created_at
    key_algorithm      = yandex_iam_service_account_key.k8s_ycr_puller.key_algorithm
    public_key         = yandex_iam_service_account_key.k8s_ycr_puller.public_key
  }
}
