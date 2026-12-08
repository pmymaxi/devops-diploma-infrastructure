# Сохраняем существующие WIF-ресурсы при переходе на условное создание через count.
# Включённое по умолчанию значение enable_jenkins_wif перемещает старые адреса в индекс [0].

moved {
  from = yandex_storage_object.kubernetes_jwks
  to   = yandex_storage_object.kubernetes_jwks[0]
}

moved {
  from = yandex_iam_workload_identity_oidc_federation.jenkins_kubernetes
  to   = yandex_iam_workload_identity_oidc_federation.jenkins_kubernetes[0]
}

moved {
  from = yandex_iam_workload_identity_federated_credential.jenkins_kubernetes
  to   = yandex_iam_workload_identity_federated_credential.jenkins_kubernetes[0]
}
