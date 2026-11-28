## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | ~> 1.12.0 |
| <a name="requirement_yandex"></a> [yandex](#requirement\_yandex) | = 0.245.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |
| <a name="provider_yandex"></a> [yandex](#provider\_yandex) | 0.245.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [yandex_compute_instance.node](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/compute_instance) | resource |
| [yandex_vpc_security_group.admin_ssh](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/vpc_security_group) | resource |
| [yandex_vpc_security_group.master_public](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/vpc_security_group) | resource |
| [yandex_vpc_security_group.traefik_nodeport](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/resources/vpc_security_group) | resource |
| [terraform_remote_state.foundation](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |
| [yandex_vpc_subnet.node](https://registry.terraform.io/providers/yandex-cloud/yandex/0.245.0/docs/data-sources/vpc_subnet) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_admin_cidrs"></a> [admin\_cidrs](#input\_admin\_cidrs) | Публичные IPv4-адреса администраторов, которым разрешён доступ | `list(string)` | n/a | yes |
| <a name="input_any_protocol"></a> [any\_protocol](#input\_any\_protocol) | Идентификатор протокола ANY для группы безопасности | `string` | n/a | yes |
| <a name="input_boot_disk_type"></a> [boot\_disk\_type](#input\_boot\_disk\_type) | Тип загрузочного диска | `string` | n/a | yes |
| <a name="input_compute_platform_id"></a> [compute\_platform\_id](#input\_compute\_platform\_id) | Платформа вычислительных ресурсов для узлов Kubernetes | `string` | n/a | yes |
| <a name="input_foundation_state_key"></a> [foundation\_state\_key](#input\_foundation\_state\_key) | Ключ Terraform State конфигурации Foundation | `string` | n/a | yes |
| <a name="input_http_port"></a> [http\_port](#input\_http\_port) | n/a | `number` | n/a | yes |
| <a name="input_https_port"></a> [https\_port](#input\_https\_port) | n/a | `number` | n/a | yes |
| <a name="input_k8s_api_port"></a> [k8s\_api\_port](#input\_k8s\_api\_port) | n/a | `number` | n/a | yes |
| <a name="input_nodes"></a> [nodes](#input\_nodes) | Параметры конфигурации узлов Kubernetes | <pre>map(object({<br/>    subnet_key        = string<br/>    cores             = number<br/>    memory_gb         = number<br/>    core_fraction     = number<br/>    boot_disk_size_gb = number<br/>    public_ip         = bool<br/>    is_control_plane  = bool<br/>    preemptible       = bool<br/>    allow_stop_update = bool<br/>  }))</pre> | n/a | yes |
| <a name="input_object_storage_bucket"></a> [object\_storage\_bucket](#input\_object\_storage\_bucket) | Имя бакета для хранения Terraform State | `string` | n/a | yes |
| <a name="input_object_storage_endpoint"></a> [object\_storage\_endpoint](#input\_object\_storage\_endpoint) | Конечная точка Yandex Object Storage | `string` | n/a | yes |
| <a name="input_object_storage_region"></a> [object\_storage\_region](#input\_object\_storage\_region) | Регион Object Storage | `string` | n/a | yes |
| <a name="input_public_ipv4_cidr"></a> [public\_ipv4\_cidr](#input\_public\_ipv4\_cidr) | Диапазон CIDR, разрешённый для публичного HTTP/HTTPS-доступа и исходящего трафика | `string` | n/a | yes |
| <a name="input_resource_prefix"></a> [resource\_prefix](#input\_resource\_prefix) | Префикс имён облачных ресурсов | `string` | n/a | yes |
| <a name="input_ssh_port"></a> [ssh\_port](#input\_ssh\_port) | n/a | `number` | n/a | yes |
| <a name="input_ssh_public_key_path"></a> [ssh\_public\_key\_path](#input\_ssh\_public\_key\_path) | Путь к открытому SSH-ключу | `string` | n/a | yes |
| <a name="input_ssh_user"></a> [ssh\_user](#input\_ssh\_user) | Имя пользователя Linux для Ansible | `string` | n/a | yes |
| <a name="input_tcp_protocol"></a> [tcp\_protocol](#input\_tcp\_protocol) | Идентификатор TCP-протокола для группы безопасности | `string` | n/a | yes |
| <a name="input_ubuntu_image_id"></a> [ubuntu\_image\_id](#input\_ubuntu\_image\_id) | Фиксированный идентификатор образа Ubuntu | `string` | n/a | yes |
| <a name="input_yc_zone"></a> [yc\_zone](#input\_yc\_zone) | Зона доступности Yandex Cloud по умолчанию | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_cluster_access"></a> [cluster\_access](#output\_cluster\_access) | Параметры SSH-подключения для Ansible и Bastion |
| <a name="output_cluster_nodes"></a> [cluster\_nodes](#output\_cluster\_nodes) | Сведения об узлах Kubernetes |
| <a name="output_kubespray_inventory"></a> [kubespray\_inventory](#output\_kubespray\_inventory) | Сформированный inventory Ansible для Kubespray |
| <a name="output_ssh_commands"></a> [ssh\_commands](#output\_ssh\_commands) | Команды SSH для подключения к узлам Kubernetes через NAT Bastion |
