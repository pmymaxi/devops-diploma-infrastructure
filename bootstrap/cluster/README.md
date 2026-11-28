# Terraform: cluster

## Локальная конфигурация

Параметры проекта находятся в `project.auto.tfvars.json`, персональные параметры администратора — в `personal.auto.tfvars`, конфигурация узлов — в `nodes.auto.tfvars.json`.

Файлы `*.auto.tfvars*` с реальными значениями не коммитятся. Для примеров в репозитории используются файлы с суффиксом `.example`.

## Запуск

Запускай Terraform из каталога `cluster` через wrapper:

```bash
./terraform.sh validate
./terraform.sh plan -out=/tmp/cluster.tfplan
./terraform.sh show /tmp/cluster.tfplan
./terraform.sh apply /tmp/cluster.tfplan
```

Wrapper получает Cloud ID, Folder ID и зону из активного профиля `yc`, читает необходимые outputs из локального состояния Bootstrap, получает короткоживущий IAM-токен для сервисного аккаунта Terraform и использует профиль `[default]` из `~/.aws/credentials` для доступа к Object Storage.

IAM-токен не записывается в `tfvars` или backend-файл. Backend-конфигурация создаётся во временном файле и удаляется после завершения команды. `terraform init` запускается автоматически без `-reconfigure` и без автоматической миграции состояния.

`apply` принимает только абсолютный путь к ранее сохранённому plan-файлу. Перед применением обязательно проверь его через `show` и убедись, что в плане нет нежелательных изменений, особенно связанных с CSI-диском Jenkins.

Старые `load-env.zsh` и `project.env.zsh` после перехода не нужно подключать через `source`.
