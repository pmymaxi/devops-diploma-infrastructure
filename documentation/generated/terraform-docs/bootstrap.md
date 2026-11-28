## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | ~> 1.12.0 |
| <a name="requirement_yandex"></a> [yandex](#requirement\_yandex) | = 0.245.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_yandex"></a> [yandex](#provider\_yandex) | 0.245.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [yandex_iam_service_account.terraform](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/iam_service_account) | resource |
| [yandex_iam_service_account_iam_member.operator_can_create_backend_key](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/iam_service_account_iam_member) | resource |
| [yandex_iam_service_account_iam_member.operator_can_impersonate](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/iam_service_account_iam_member) | resource |
| [yandex_resourcemanager_folder_iam_member.terraform_roles](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/resourcemanager_folder_iam_member) | resource |
| [yandex_storage_bucket.terraform_state](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/storage_bucket) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_bucket_name"></a> [bucket\_name](#input\_bucket\_name) | Глобально уникальное имя закрытого бакета для Terraform State. Используйте строчные латинские буквы, цифры и дефисы. | `string` | n/a | yes |
| <a name="input_cloud_id"></a> [cloud\_id](#input\_cloud\_id) | Идентификатор облака Yandex Cloud. Документация: https://cloud.yandex.ru/docs/resource-manager/operations/cloud/get-id | `string` | n/a | yes |
| <a name="input_default_zone"></a> [default\_zone](#input\_default\_zone) | Зона доступности Yandex Cloud по умолчанию. Документация: https://cloud.yandex.ru/docs/overview/concepts/geo-scope | `string` | n/a | yes |
| <a name="input_folder_id"></a> [folder\_id](#input\_folder\_id) | Идентификатор каталога Yandex Cloud. Документация: https://cloud.yandex.ru/docs/resource-manager/operations/folder/get-id | `string` | n/a | yes |
| <a name="input_operator_subject"></a> [operator\_subject](#input\_operator\_subject) | Необязательный субъект IAM, которому разрешено выполнять impersonation сервисного аккаунта Terraform, например userAccount:<USER\_ID>. Оставьте поле пустым, чтобы настроить impersonation позднее. | `string` | `""` | no |
| <a name="input_service_account_name"></a> [service\_account\_name](#input\_service\_account\_name) | Имя сервисного аккаунта, используемого основными конфигурациями Terraform. | `string` | `"sa-terraform-diploma"` | no |
| <a name="input_terraform_roles"></a> [terraform\_roles](#input\_terraform\_roles) | Роли на уровне каталога, назначаемые сервисному аккаунту Terraform. | `set(string)` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_cluster_backend_key"></a> [cluster\_backend\_key](#output\_cluster\_backend\_key) | Рекомендуемый ключ S3 backend для состояния временного кластера Kubernetes. |
| <a name="output_foundation_backend_key"></a> [foundation\_backend\_key](#output\_foundation\_backend\_key) | Рекомендуемый ключ S3 backend для постоянного состояния Foundation. |
| <a name="output_state_bucket_name"></a> [state\_bucket\_name](#output\_state\_bucket\_name) | Имя закрытого бакета Object Storage для удалённого хранения Terraform State. |
| <a name="output_terraform_service_account_id"></a> [terraform\_service\_account\_id](#output\_terraform\_service\_account\_id) | Идентификатор сервисного аккаунта, используемого основными конфигурациями Terraform. |
| <a name="output_terraform_service_account_name"></a> [terraform\_service\_account\_name](#output\_terraform\_service\_account\_name) | Имя сервисного аккаунта Terraform. |
