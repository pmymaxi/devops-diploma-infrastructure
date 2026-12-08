# Поэтапная настройка Kubernetes Workload Identity Federation

## Назначение

Terraform Main создаёт сетевую инфраструктуру и виртуальные машины Kubernetes до запуска Kubespray. Публичные ключи ServiceAccount Token (JWKS) доступны через Kubernetes API только после запуска API-сервера. Поэтому публикация JWKS и создание Jenkins Workload Identity Federation выполняются отдельным этапом после установки Kubernetes.

## Совместимость с существующим Terraform State

Переменная `enable_jenkins_wif` по умолчанию имеет значение `true`. Это сохраняет прежнее поведение существующего Main deployment.

В конфигурацию добавлены `moved` blocks для перевода существующих адресов трёх WIF-ресурсов в адреса с индексом `[0]`. При значении `true` Terraform должен перенести адреса в State без пересоздания ресурсов.

**Не устанавливайте `enable_jenkins_wif=false` для существующего State, в котором WIF уже создан.** В таком случае Terraform запланирует удаление WIF-ресурсов. Значение `false` предназначено только для первоначального создания новой инфраструктуры с пустым Main State.

## Этап A. Первоначальное создание Infrastructure

Для нового, пустого Main State отключите WIF на время первоначального создания ресурсов. При проверке конфигурации также передавайте это значение, чтобы Terraform не пытался читать ещё не созданный JWKS-файл:

```bash
cd main
terraform validate -var='enable_jenkins_wif=false'
terraform plan -var='enable_jenkins_wif=false' -out=/tmp/devops-diploma-main-foundation.tfplan
terraform show /tmp/devops-diploma-main-foundation.tfplan
```

Проверьте план. Он не должен содержать удаление существующих ресурсов, поскольку этот этап предназначен только для нового пустого State. После проверки примените сохранённый plan:

```bash
terraform apply /tmp/devops-diploma-main-foundation.tfplan
```

## Этап B. Установка Kubernetes

После успешного Terraform Apply выполните генерацию Kubespray inventory, инфраструктурный preflight и установку Kubernetes существующими сценариями проекта.

Затем настройте локальный kubeconfig и SSH-туннель к Kubernetes API. По умолчанию скрипт туннеля проекта устанавливает kubeconfig в `~/.kube/devops-diploma-selfhosted.yaml`.

## Этап C. Получение JWKS

Из корня инфраструктурного репозитория выполните:

```bash
./main/scripts/fetch-kubernetes-jwks.sh
```

При необходимости можно указать другой kubeconfig:

```bash
KUBECONFIG="$HOME/.kube/devops-diploma-selfhosted.yaml" \
  ./main/scripts/fetch-kubernetes-jwks.sh
```

Скрипт:

- проверяет подключение к Kubernetes API;
- читает OIDC discovery configuration;
- сравнивает фактический `issuer` с `foundation.kubernetes_oidc_issuer` из Main tfvars;
- получает JWKS через `/openid/v1/jwks`;
- проверяет структуру JSON и наличие ключей;
- атомарно записывает файл `main/.generated/cluster-jwks.json` с правами `0600`.

## Этап D. Активация WIF

После успешного получения JWKS включите WIF и создайте отдельный plan:

```bash
cd main
terraform plan -var='enable_jenkins_wif=true' -out=/tmp/devops-diploma-main-wif.tfplan
terraform show /tmp/devops-diploma-main-wif.tfplan
```

Проверьте, что план добавляет JWKS object, OIDC federation и federated credential, но не пересоздаёт Foundation или Kubernetes VM. Затем примените именно проверенный plan:

```bash
terraform apply /tmp/devops-diploma-main-wif.tfplan
```

После активации WIF можно выполнять существующий `configure-jenkins-wif.yml`, который формирует Kubernetes Secret с Terraform inputs для Jenkins.

## Важно

- Этот документ описывает двухфазную настройку WIF, но не заменяет локальный Terraform runner и общий Deploy orchestrator.
- Не выполняйте команды из этапа A против существующего рабочего State без проверки его содержимого.
- Локальные команды выше предполагают, что Terraform уже инициализирован с правильным Main backend и настроены credentials для provider и S3 backend.
- `fetch-kubernetes-jwks.sh` не меняет Kubernetes, а только читает публичную OIDC discovery configuration и JWKS.
