# Terraform runner для Foundation

Этот runner использует ту же модель выполнения, что и runner кластера.

## Однократная настройка

Из этой директории выполните:

```bash
chmod 755 terraform.sh
bash -n terraform.sh
terraform fmt -check
```

Следующие входные параметры остаются в существующих файлах:

- `foundation.auto.tfvars.json`: настройки ресурсов Foundation, `default_zone` и адрес S3.
- `personal.auto.tfvars`: `cloud_id` и `folder_id`.

Runner получает имя бакета, идентификатор сервисного аккаунта и ключ Foundation backend из выходных параметров локального Bootstrap state. Регион S3 определяется на основе `default_zone`. Runner получает краткосрочный IAM-токен с помощью `yc iam create-token --impersonate-service-account-id ...` и считывает учётные данные Object Storage из профиля `[default]` файла `~/.aws/credentials`.

## Команды

```bash
./terraform.sh validate
./terraform.sh plan -out=/tmp/foundation.tfplan
./terraform.sh show /tmp/foundation.tfplan
./terraform.sh apply /tmp/foundation.tfplan
```

Команда `apply` принимает только один абсолютный путь к сохранённому plan-файлу. Команда `destroy` заблокирована. Для `state` разрешены только операции `list`, `show` и `pull`.

Runner создаёт временную конфигурацию backend с правами `0600` и удаляет её после завершения работы. IAM-токен не сохраняется в файл. Диагностические сообщения `terraform init` выводятся в stderr, чтобы команда `./terraform.sh output -raw NAME > file` записывала в файл только запрошенное значение.

Не применяйте plan до проверки изменений ресурсов. В частности, убедитесь в отсутствии неожиданных изменений NAT, VPC, CSI/IAM и Container Registry.