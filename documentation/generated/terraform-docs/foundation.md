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
| [yandex_compute_instance.nat](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/compute_instance) | resource |
| [yandex_container_registry.diploma](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/container_registry) | resource |
| [yandex_container_registry_iam_binding.k8s_ycr_puller](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/container_registry_iam_binding) | resource |
| [yandex_iam_service_account.k8s_csi_driver](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/iam_service_account) | resource |
| [yandex_iam_service_account.k8s_ycr_puller](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/iam_service_account) | resource |
| [yandex_iam_service_account_key.k8s_csi_driver](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/iam_service_account_key) | resource |
| [yandex_iam_service_account_key.k8s_ycr_puller](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/iam_service_account_key) | resource |
| [yandex_lockbox_secret.k8s_csi_driver](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/lockbox_secret) | resource |
| [yandex_lockbox_secret.k8s_ycr_puller](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/lockbox_secret) | resource |
| [yandex_resourcemanager_folder_iam_member.k8s_csi_driver](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/resourcemanager_folder_iam_member) | resource |
| [yandex_vpc_address.nat_public](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/vpc_address) | resource |
| [yandex_vpc_network.diploma](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/vpc_network) | resource |
| [yandex_vpc_route_table.k8s_nat](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/vpc_route_table) | resource |
| [yandex_vpc_security_group.k8s_internal](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/vpc_security_group) | resource |
| [yandex_vpc_security_group.nat_bastion](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/vpc_security_group) | resource |
| [yandex_vpc_subnet.k8s](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/vpc_subnet) | resource |
| [yandex_vpc_subnet.nat](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/vpc_subnet) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_cloud_id"></a> [cloud\_id](#input\_cloud\_id) | Идентификатор облака в Yandex Cloud. Документация: https://cloud.yandex.ru/docs/resource-manager/operations/cloud/get-id | `string` | n/a | yes |
| <a name="input_csi_driver"></a> [csi\_driver](#input\_csi\_driver) | Параметры учётной записи для драйвера Yandex Cloud CSI | <pre>object({<br/>    service_account_name_suffix = string<br/>    service_account_description = string<br/><br/>    lockbox_secret_name_suffix = string<br/>    lockbox_secret_description = string<br/><br/>    purpose_label = string<br/>    folder_role   = string<br/><br/>    key_description = string<br/>    key_algorithm   = string<br/>    key_format      = string<br/><br/>    private_key_entry = string<br/>  })</pre> | n/a | yes |
| <a name="input_default_zone"></a> [default\_zone](#input\_default\_zone) | Зона доступности Yandex Cloud по умолчанию. Документация: https://cloud.yandex.ru/docs/overview/concepts/geo-scope | `string` | n/a | yes |
| <a name="input_folder_id"></a> [folder\_id](#input\_folder\_id) | Идентификатор каталога в Yandex Cloud. Документация: https://cloud.yandex.ru/docs/resource-manager/operations/folder/get-id | `string` | n/a | yes |
| <a name="input_nat_admin_cidrs"></a> [nat\_admin\_cidrs](#input\_nat\_admin\_cidrs) | Диапазоны IPv4-адресов, которым разрешён SSH-доступ к NAT Bastion | `list(string)` | n/a | yes |
| <a name="input_nat_http_cidrs"></a> [nat\_http\_cidrs](#input\_nat\_http\_cidrs) | Диапазоны IPv4-адресов, которым разрешён доступ к входящему HTTP-трафику Kubernetes через NAT | `list(string)` | <pre>[<br/>  "0.0.0.0/0"<br/>]</pre> | no |
| <a name="input_nat_http_port"></a> [nat\_http\_port](#input\_nat\_http\_port) | HTTP-порт для входящего трафика Kubernetes | `number` | `80` | no |
| <a name="input_nat_instance"></a> [nat\_instance](#input\_nat\_instance) | Параметры конфигурации NAT-инстанса и Bastion | <pre>object({<br/>    name                      = string<br/>    hostname                  = string<br/>    username                  = string<br/>    image_id                  = string<br/>    platform_id               = string<br/>    cores                     = number<br/>    memory_gb                 = number<br/>    core_fraction             = number<br/>    disk_size_gb              = number<br/>    disk_type                 = string<br/>    preemptible               = bool<br/>    public_ip                 = bool<br/>    allow_stopping_for_update = bool<br/>  })</pre> | n/a | yes |
| <a name="input_nat_ssh_public_key_path"></a> [nat\_ssh\_public\_key\_path](#input\_nat\_ssh\_public\_key\_path) | Путь к открытому SSH-ключу для NAT-инстанса и Bastion | `string` | n/a | yes |
| <a name="input_nat_subnet"></a> [nat\_subnet](#input\_nat\_subnet) | Выделенная подсеть для NAT-инстанса и Bastion | <pre>object({<br/>    zone = string<br/>    cidr = string<br/>  })</pre> | n/a | yes |
| <a name="input_resource_prefix"></a> [resource\_prefix](#input\_resource\_prefix) | Префикс имён ресурсов проекта | `string` | n/a | yes |
| <a name="input_subnets"></a> [subnets](#input\_subnets) | Подсети, сгруппированные по логическим идентификаторам зон доступности | <pre>map(object({<br/>    zone = string<br/>    cidr = string<br/>  }))</pre> | n/a | yes |
| <a name="input_vpc_cidr"></a> [vpc\_cidr](#input\_vpc\_cidr) | Диапазон IPv4-адресов VPC в формате CIDR | `string` | n/a | yes |
| <a name="input_ycr_puller"></a> [ycr\_puller](#input\_ycr\_puller) | Параметры учётной записи Kubernetes для загрузки образов из Yandex Container Registry | <pre>object({<br/>    service_account_name_suffix = string<br/>    service_account_description = string<br/><br/>    lockbox_secret_name_suffix = string<br/>    lockbox_secret_description = string<br/><br/>    purpose_label = string<br/><br/>    registry_role = string<br/><br/>    key_description = string<br/>    key_algorithm   = string<br/>    key_format      = string<br/><br/>    private_key_entry = string<br/>  })</pre> | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_container_registry_endpoint"></a> [container\_registry\_endpoint](#output\_container\_registry\_endpoint) | Адрес реестра Docker |
| <a name="output_container_registry_id"></a> [container\_registry\_id](#output\_container\_registry\_id) | Идентификатор реестра Yandex Container Registry |
| <a name="output_folder_id"></a> [folder\_id](#output\_folder\_id) | Идентификатор каталога Yandex Cloud |
| <a name="output_k8s_csi_driver_key_metadata"></a> [k8s\_csi\_driver\_key\_metadata](#output\_k8s\_csi\_driver\_key\_metadata) | Несекретные метаданные авторизованного ключа драйвера CSI |
| <a name="output_k8s_csi_driver_lockbox_secret_id"></a> [k8s\_csi\_driver\_lockbox\_secret\_id](#output\_k8s\_csi\_driver\_lockbox\_secret\_id) | Идентификатор секрета Lockbox с закрытым ключом драйвера CSI |
| <a name="output_k8s_csi_driver_service_account_id"></a> [k8s\_csi\_driver\_service\_account\_id](#output\_k8s\_csi\_driver\_service\_account\_id) | Идентификатор сервисного аккаунта драйвера Yandex Cloud CSI |
| <a name="output_k8s_internal_security_group_id"></a> [k8s\_internal\_security\_group\_id](#output\_k8s\_internal\_security\_group\_id) | Идентификатор группы безопасности для внутреннего взаимодействия узлов Kubernetes |
| <a name="output_k8s_nat_route_table_id"></a> [k8s\_nat\_route\_table\_id](#output\_k8s\_nat\_route\_table\_id) | Идентификатор таблицы маршрутизации NAT для Kubernetes |
| <a name="output_k8s_ycr_puller_key_metadata"></a> [k8s\_ycr\_puller\_key\_metadata](#output\_k8s\_ycr\_puller\_key\_metadata) | Несекретные метаданные, необходимые для восстановления JSON авторизованного ключа |
| <a name="output_k8s_ycr_puller_lockbox_secret_id"></a> [k8s\_ycr\_puller\_lockbox\_secret\_id](#output\_k8s\_ycr\_puller\_lockbox\_secret\_id) | Секрет Lockbox, содержащий закрытую часть авторизованного ключа |
| <a name="output_k8s_ycr_puller_service_account_id"></a> [k8s\_ycr\_puller\_service\_account\_id](#output\_k8s\_ycr\_puller\_service\_account\_id) | Идентификатор сервисного аккаунта, используемого Kubernetes для загрузки образов |
| <a name="output_nat_bastion_security_group_id"></a> [nat\_bastion\_security\_group\_id](#output\_nat\_bastion\_security\_group\_id) | Идентификатор группы безопасности NAT/Bastion |
| <a name="output_nat_instance_id"></a> [nat\_instance\_id](#output\_nat\_instance\_id) | Идентификатор виртуальной машины NAT/Bastion |
| <a name="output_nat_instance_private_ip"></a> [nat\_instance\_private\_ip](#output\_nat\_instance\_private\_ip) | Внутренний IPv4-адрес NAT/Bastion |
| <a name="output_nat_instance_public_ip"></a> [nat\_instance\_public\_ip](#output\_nat\_instance\_public\_ip) | Статический публичный IPv4-адрес NAT/Bastion |
| <a name="output_nat_instance_ssh_user"></a> [nat\_instance\_ssh\_user](#output\_nat\_instance\_ssh\_user) | Имя пользователя SSH, настроенное на NAT Bastion |
| <a name="output_nat_subnet_cidr"></a> [nat\_subnet\_cidr](#output\_nat\_subnet\_cidr) | Диапазон адресов выделенной подсети NAT в формате CIDR |
| <a name="output_nat_subnet_id"></a> [nat\_subnet\_id](#output\_nat\_subnet\_id) | Идентификатор выделенной подсети NAT |
| <a name="output_subnet_cidrs"></a> [subnet\_cidrs](#output\_subnet\_cidrs) | Диапазоны адресов подсетей в формате CIDR |
| <a name="output_subnet_ids"></a> [subnet\_ids](#output\_subnet\_ids) | Идентификаторы подсетей по зонам доступности |
| <a name="output_vpc_cidr"></a> [vpc\_cidr](#output\_vpc\_cidr) | Диапазон IPv4-адресов сети VPC в формате CIDR |
| <a name="output_vpc_id"></a> [vpc\_id](#output\_vpc\_id) | Идентификатор сети VPC |
