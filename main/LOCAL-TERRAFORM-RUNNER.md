# Локальный Terraform runner для Main

`terraform.sh` — единая локальная точка входа для ручного управления Terraform Main. Jenkins продолжает использовать отдельный `ci/wif-terraform.sh`, поскольку он получает Kubernetes projected token и выполняет token exchange внутри кластера.

## Предварительные условия

- Bootstrap должен быть создан, а его локальный Terraform State — доступен.
- В `main/backend.hcl` должны быть указаны правильные endpoint, bucket, region и key.
- Bucket в `main/backend.hcl` должен совпадать с output `state_bucket_name` Bootstrap.
- Активный профиль `yc` должен иметь права `iam.serviceAccounts.accessKeyAdmin` на Terraform Service Account (Bootstrap назначает это право субъекту `operator_subject`).
- Нужны `yc`, `terraform`, `jq` и `curl`.

Runner получает ID Terraform Service Account из Bootstrap State, создаёт отдельный IAM token для Terraform Provider через impersonation и использует IAM token активного оператора для выпуска временных S3 credentials. Временная S3 policy ограничена Main State object и соответствующим `.tflock` object. Credentials действуют один час и не записываются в файлы.

При инициализации runner использует копию `backend.hcl` во временном файле и принудительно задаёт `use_lockfile = true`. Сам локальный `backend.hcl` не изменяется. Jenkins runner также использует `use_lockfile = true`, поэтому оба способа запуска используют единый механизм блокировки.

## Команды

```bash
cd devops-diploma-infrastructure

# Проверка синтаксиса и конфигурации без подключения к удалённому State
./main/terraform.sh validate

# Форматирование
./main/terraform.sh fmt -recursive

# План Main с текущим значением enable_jenkins_wif=true
./main/terraform.sh plan

# План первого этапа чистого развёртывания без WIF
./main/terraform.sh plan -var='enable_jenkins_wif=false'

# Применение только заранее сохранённого и проверенного plan
./main/terraform.sh apply "$(realpath main/.generated/local-main.tfplan)"

# Просмотр outputs и State
./main/terraform.sh output
./main/terraform.sh state list
```

`plan` всегда сохраняет файл в `main/.generated/local-main.tfplan`. Перед `apply` необходимо просмотреть полный план, который runner выводит после создания. Команда `apply` не формирует новый план, а применяет только переданный сохранённый файл.

`destroy` и изменяющие команды `terraform state` через этот runner не поддерживаются. Для удаления будет отдельный сценарий с предварительными проверками и защитой постоянных ресурсов.

## Важные ограничения

- Не запускайте локальный `apply` одновременно с Jenkins Infrastructure Pipeline. S3 lock-файл защищает State от параллельной записи, но не заменяет организационную координацию двух операторов.
- Не используйте `enable_jenkins_wif=false` для действующей инфраструктуры: это запланирует удаление действующих JWKS object, Federation и Federated Credential.
- Для первоначального развёртывания `false` применяется только на отдельном первом этапе, а после получения JWKS выполняется отдельный Plan/Apply с `true`.
