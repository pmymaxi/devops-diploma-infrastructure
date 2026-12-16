# Дипломный практикум в Yandex.Cloud. "DevOps Diploma — автоматизированное развёртывание инфраструктуры и Kubernetes"

## 1. Общее описание проекта

Дипломный проект предназначен для развёртывания собственной Kubernetes инфраструктуры в Yandex Cloud и организации CI/CD для управления инфраструктурой и приложением. В проект входят Terraform конфигурации облачных ресурсов, Ansible и Kubespray для подготовки серверов и установки Kubernetes, а также Helm-релизы и Kubernetes манифесты для установки платформенных компонентов.

Развёртывание разделено на три Git-репозитория: инфраструктура и оркестрация Deploy, конфигурация Kubernetes-платформы и демонстрационное приложение. Jenkins запускает отдельные Pipeline для Infrastructure и Demo App. Для доступа к Yandex Cloud из Jenkins используется Workload Identity Federation (WIF), а образы приложения хранятся в Yandex Container Registry.

## 2. Требования к инструментам и окружению

### 2.1. Рабочее окружение

Для первоначального развёртывания требуется Linux-окружение с Bash и GNU Make. Скрипты используют стандартные Unix-утилиты, SSH, Python 3 и инструменты Yandex Cloud. Все три репозитория должны находиться рядом в одном рабочем каталоге:

```text
devops-diploma-repos/
├── devops-diploma-infrastructure/
├── devops-diploma-kubernetes/
└── devops-demo-app/
```

### 2.2. Инструменты локального Deploy

| Инструмент | Назначение и версия |
|---|---|
| Git | Получение трёх репозиториев и инициализация Kubespray submodule. |
| GNU Make | Единая точка запуска этапов Deploy и Destroy. |
| Bash | Выполнение вспомогательных скриптов и Terraform runners. |
| Terraform | Версия `1.12.x` (`required_version = "~> 1.12.0"`). |
| Yandex Cloud Terraform Provider | Версия `0.245.0`, зафиксирована в Terraform-конфигурациях и lock-файлах. |
| Yandex Cloud CLI (`yc`) | Аутентификация оператора, получение данных Lockbox и работа с ресурсами Yandex Cloud. |
| Python 3 | Работа Ansible, утилит генерации и проверки inventory. |
| Ansible | Выполнение playbook и ролей; версия должна соответствовать используемой версии Kubespray. |
| Ansible Collections | Устанавливаются по `ansible/requirements.yml`. Зафиксированы версии коллекций `ansible.utils`, `community.crypto`, `community.general`, `ansible.netcommon`, `ansible.posix`, `community.docker` и `kubernetes.core`. |
| Python packages | `kubernetes==36.0.3`, `PyYAML==6.0.3`, `jsonpatch==1.33` из `ansible/requirements.txt`. |
| kubectl | Клиент для работы с Kubernetes API. В Demo App Pipeline явно загружается версия `v1.36.4`. |
| Helm | Установка и обновление Jenkins, Traefik и kube-prometheus-stack. |
| jq и curl | Обработка JSON, запросы к API и вспомогательные операции Terraform runners. |
| SSH-клиент, ssh-agent, ssh-add, ssh-keygen, ss | Подключение к узлам через NAT/Bastion и проверка SSH-туннеля к Kubernetes API. |

Ansible virtualenv, который ожидает `Makefile` и preflight-скрипт, по умолчанию располагается в `~/.venvs/devops-diploma-kubespray-v2.32.0`. Суффикс `v2.32.0` относится к версии Kubespray, а не к версии Ansible.

Зависимости Python и Ansible устанавливаются из каталога `devops-diploma-kubernetes/ansible`:

```bash
python3 -m pip install -r requirements.txt
ansible-galaxy collection install -r requirements.yml
```

Kubespray подключён как Git submodule. После клонирования репозитория необходимо инициализировать его:

```bash
git -C devops-diploma-kubernetes submodule update --init --recursive
```

В `kubespray/galaxy.yml` указана версия Kubespray `2.32.0`.

### 2.3. Используемые версии компонентов платформы

Версии, зафиксированные непосредственно в файлах проекта:

| Компонент | Версия / значение |
|---|---|
| Kubernetes | `1.36.4` — значение `kube_version` в inventory Kubespray. |
| Kubespray | `2.32.0` — версия коллекции в submodule. |
| Yandex Cloud CSI Driver | `v1.3.0`, зафиксирован также upstream commit. |
| Jenkins Helm chart | `5.13.5`. |
| Jenkins Controller | `jenkins/jenkins:2.580.3-jdk25`. |
| Jenkins inbound agent | `jenkins/inbound-agent:3395.v6e5377b_0fb_3c-5-jdk25`. |
| Traefik Helm chart | `42.4.1`. |
| kube-prometheus-stack Helm chart | `93.6.1`. |
| Rootless BuildKit | `moby/buildkit:v0.20.2-rootless`. |
| Terraform в Infrastructure Pipeline | `1.12.0`. |
| Alpine в Jenkins agents | `3.22`. |

Версии Helm charts задаются в `ansible/roles/*/defaults/main.yml`, версии образов Jenkins и BuildKit — в соответствующих `values.yaml` и Jenkinsfile.

### 2.4. Yandex Cloud и доступы

Для работы необходимы:

- облако и каталог Yandex Cloud, в котором будут создаваться ресурсы;
- учётная запись оператора Yandex Cloud CLI с правами, необходимыми для первоначального Bootstrap и управления проектом;
- сервисный аккаунт Terraform, который создаётся Bootstrap;
- закрытый Object Storage bucket для Terraform Main State;
- Yandex Lockbox для хранения закрытых частей ключей сервисных аккаунтов;
- Yandex Container Registry для Docker-образа приложения;
- SSH-ключ для доступа к NAT/Bastion и узлам Kubernetes.

Bootstrap хранит собственный Terraform State локально, поскольку именно он создаёт Object Storage bucket для последующего Main State. Main State хранится в Object Storage Yandex Cloud. Локальный Terraform runner и Jenkins используют один Main backend и блокировку State через S3 lock-файл.

Jenkins не использует постоянный IAM-ключ для обращения к Yandex Cloud. Kubernetes ServiceAccount выдаёт projected OIDC token, который обменивается через WIF на краткосрочный IAM token. Infrastructure Pipeline дополнительно выпускает временные S3-совместимые credentials с ограниченной политикой доступа к объекту Main State и lock-файлу.

### 2.5. Локальные конфигурационные файлы

Для работы используются локальные файлы параметров, которые не должны публиковаться в Git:

```text
devops-diploma-infrastructure/bootstrap/terraform.tfvars
devops-diploma-infrastructure/bootstrap/personal.auto.tfvars
devops-diploma-infrastructure/main/backend.hcl
devops-diploma-infrastructure/main/main.auto.tfvars.json
devops-diploma-infrastructure/main/personal.auto.tfvars
```

В репозитории есть файлы-примеры `*.example`. В них описан формат параметров без персональных значений. Фактические значения Cloud ID, Folder ID, CIDR, идентификаторов образов, SSH-путей, параметров VM, Object Storage и других настроек задаются через tfvars и переменные, а не должны переноситься в README.

Путь к SSH-ключу по умолчанию: `~/.ssh/id_ed25519_k8s_nodes`. Путь к kubeconfig по умолчанию: `~/.kube/devops-diploma-selfhosted.yaml`. Основные переопределяемые параметры Make: `K8S_DIR`, `KUBECONFIG`, `SSH_PRIVATE_KEY_PATH`, `KUBE_API_LOCAL_PORT`, `KUBESPRAY_VENV`, `WIF_ENABLED` и `DESTROY_BACKUP_DIR`.

### 2.6. Проверка рабочего окружения

После размещения репозиториев, инициализации submodule и подготовки конфигурационных файлов из каталога `devops-diploma-infrastructure` выполняется:

```bash
make help
make preflight
```

`preflight` проверяет структуру репозиториев, наличие инструментов, Terraform Main, конфигурацию Ansible, доступность узлов и сетевые параметры, Kubespray inventory и синтаксис playbook. Проверка Terraform plan не выполняет Apply. Полный состав проверок приведён в `devops-diploma-kubernetes/ansible/scripts/deploy-preflight.sh`.

## 3. Репозитории проекта

| Репозиторий | Назначение |
|---|---|
| `devops-diploma-infrastructure` | Terraform Bootstrap и Main, создание облачных ресурсов, Makefile-оркестрация Deploy/Destroy и Jenkins Infrastructure Pipeline. |
| `devops-diploma-kubernetes` | Kubespray submodule, Ansible inventory, playbook и роли для настройки узлов, установки Kubernetes-платформы, сетевых компонентов, CSI, Jenkins и мониторинга. |
| `devops-demo-app` | Исходный код демонстрационного приложения, Dockerfile, Kubernetes-манифесты, smoke test и Jenkins Application Pipeline. |

Репозитории связаны не через копирование исходников друг в друга, а через Terraform outputs, Ansible inventory, Kubernetes API, Helm values и CI/CD. Для локального Deploy важна их совместная структура каталогов, описанная в разделе 2.1.

# 4. Репозиторий `devops-diploma-infrastructure`

## 4.1. Назначение

Репозиторий отвечает за создание и изменение инфраструктуры Yandex Cloud. Terraform разделён на два корневых модуля: Bootstrap создаёт первоначальные IAM-ресурсы и bucket для удалённого State, а Main разворачивает сетевую основу, NAT/Bastion, виртуальные машины Kubernetes, Container Registry, сервисные аккаунты, хранилища и WIF.

`Makefile` связывает Terraform, Ansible и Kubespray в единый порядок развёртывания. В этом же репозитории находится Jenkinsfile Infrastructure Pipeline: при изменении репозитория Jenkins выполняет Terraform Plan и Apply с использованием Kubernetes Agent и WIF.

## 4.2. Структура корневого каталога

| Файл / каталог | Назначение |
|---|---|
| `.gitignore` | Исключает Terraform State, планы, локальные tfvars, backend-конфигурацию, ключи, сертификаты, резервные копии и прочие локальные артефакты. Для документации оставляет в Git только сгенерированные terraform-docs Markdown. |
| `Jenkinsfile` | Описывает Infrastructure Pipeline: создаёт Kubernetes Agent Pod, устанавливает Terraform и утилиты, получает WIF-аутентификацию, выполняет Plan и Apply. |
| `Makefile` | Главная точка управления Deploy, проверками, повторными запусками и безопасным полным Destroy. |
| `README.md` | В архиве исходников файл пустой; данный документ предназначен для общей документации проекта. |
| `bootstrap/` | Первоначальная инфраструктура и локальный Terraform State. |
| `ci/` | Скрипты аутентификации WIF и выполнения Terraform в Jenkins. |
| `documentation/` | Руководства по Makefile и сгенерированная документация Terraform-модулей. |
| `main/` | Основная Terraform-конфигурация и модули инфраструктуры проекта. |
| `scripts/` | Вспомогательные скрипты для подготовки и завершения полного Destroy в Yandex Cloud. |

## 4.3. Файл `Makefile` НАХОДИТСЯ В РЕЖИМЕ ТЕСТИРОВАНИЯ, МОЖЕТ ВЫПОЛНЯТЬСЯ НЕ КОРРЕКТНО

`Makefile` — единый интерфейс управления проектом. Он не дублирует логику Terraform или Ansible: для выполнения операций вызывает соответствующие runners, скрипты и playbook из соседнего Kubernetes-репозитория.
Полная последовательность команд, переменные и сценарии повторного запуска описаны в `documentation/MAKE_GUIDE.md`.

## 4.4. Каталог `bootstrap/`

Bootstrap выполняется первым и не использует удалённый backend: он создаёт сам bucket, в котором позднее будет храниться Terraform Main State.

| Файл | Назначение |
|---|---|
| `main.tf` | Создаёт сервисный аккаунт Terraform, назначает ему роли, при необходимости настраивает права оператора на impersonation и управление ключами, создаёт bucket Terraform State и отдельный каталог Jenkins Identity с правами Terraform SA. |
| `providers.tf` | Объявляет Terraform `~> 1.12.0`, Yandex provider `0.245.0` и передаёт Cloud ID, Folder ID и зону в provider. |
| `variables.tf` | Описывает входные параметры Bootstrap: облако, каталог, зону, имя bucket, сервисного аккаунта, роли, субъект оператора, параметры Jenkins Identity и режим Destroy. Для имени bucket заданы проверки формата. |
| `outputs.tf` | Возвращает ID и имя Terraform Service Account, имя State bucket и ID каталога Jenkins Identity. |
| `terraform.sh` | Единый runner Bootstrap. Выбирает режим авторизации оператора или Terraform SA, инициализирует локальный State, выполняет validate/plan/apply, проверяет сохранённые планы и запрещает обычному Apply выполнять удаления. Удаление выполняется отдельной парой destroy-plan/destroy-apply с подтверждением. |
| `terraform.tfvars.example` | Пример общих параметров Bootstrap без конкретных значений пользователя. |
| `personal.auto.tfvars.example` | Пример персональных параметров Bootstrap. |
| `terraform.tfvars`, `personal.auto.tfvars` | Локальные рабочие параметры текущего окружения. Не должны публиковаться в Git или переноситься в общую документацию. |
| `.terraform.lock.hcl` | Фиксирует выбранные версии Terraform providers и контрольные суммы пакетов. |
| `bootstrap-manual.tfplan` | Сохранённый бинарный Terraform plan из рабочего окружения. Это артефакт запуска, не исходный код и не шаблон для повторного использования. |

## 4.5. Каталог `ci/`

| Файл | Назначение |
|---|---|
| `wif-terraform.sh` | Основной runner Jenkins Infrastructure Pipeline. Читает Kubernetes projected token и параметры из смонтированного Kubernetes Secret, получает IAM token Jenkins SA, обменивает его на IAM token Terraform SA, выпускает временные S3 credentials, настраивает Main backend, выполняет Plan или Apply и проверяет сохранённый plan на предмет удалений и замен. |

`wif-terraform.sh` ограничивает S3-доступ объектом Main Terraform State и файлом блокировки. Временные ключи создаются на время запуска, а не хранятся как постоянные credentials в репозитории.

## 4.6. Каталог `documentation/`

| Файл | Назначение |
|---|---|
| `MAKE_GUIDE.md` | Подробная инструкция по Makefile: расположение репозиториев, подготовка инструментов, параметры, первичный Deploy, повторное выполнение этапов и полный Destroy. |
| `generated/terraform-docs/bootstrap.md` | Сгенерированная документация входных и выходных параметров Bootstrap. |
| `generated/terraform-docs/foundation.md` | Сгенерированная документация параметров и outputs модуля Foundation. |
| `generated/terraform-docs/cluster.md` | Сгенерированная документация параметров и outputs модуля Cluster. |

## 4.7. Каталог `main/`

Main — основная Terraform-конфигурация. В ней используются два локальных runner-а для разных контекстов: `main/terraform.sh` применяется локальным оператором и Makefile, а `ci/wif-terraform.sh` — Jenkins Pipeline. Оба работают с одним удалённым Main State в Object Storage.

### Файлы корневого каталога `main/`

| Файл / каталог | Назначение |
|---|---|
| `main.tf` | Подключает модули `jenkins-identity`, `foundation` и `cluster`, передаёт между ними параметры и outputs. |
| `backend.tf` | Объявляет S3 backend без жёстко заданных параметров bucket и endpoint. Они передаются через `backend.hcl` или временную конфигурацию runner-а. |
| `backend.hcl.example` | Пример параметров S3 backend для Yandex Object Storage. Реальный `backend.hcl` создаётся в локальном окружении. |
| `providers.tf` | Фиксирует Terraform и Yandex provider, настраивает провайдер данными облака и каталога. |
| `variables.tf` | Описывает общие параметры Main, конфигурации Foundation и Cluster, Terraform SA, Jenkins Identity и переключатель `enable_jenkins_wif`. |
| `outputs.tf` | Экспортирует сетевые идентификаторы, Registry, NAT IP, Kubernetes nodes и SSH-параметры, inventory Kubespray, JWKS/WIF, метаданные CSI и YCR Service Accounts. |
| `terraform.sh` | Локальный Main runner. Получает outputs Bootstrap, формирует временные credentials для provider и S3 backend, выполняет операции Main и защищает Apply проверкой сохранённого plan. Поддерживает validate, fmt, plan, apply, output, show, state и providers; обычное выполнение destroy ограничено отдельным сценарием проекта. |
| `LOCAL-TERRAFORM-RUNNER.md` | Инструкция по локальному runner, его авторизации, планированию, применению сохранённого plan и ограничениям. |
| `WIF-STAGED-DEPLOYMENT.md` | Описывает поэтапную активацию WIF после установки Kubernetes и получения JWKS, а также ограничения совместимости с существующим State. |
| `main.auto.tfvars.json`, `personal.auto.tfvars`, `backend.hcl` | Локальные рабочие параметры Main. Содержимое зависит от конкретного облака и пользователя; не публикуется в документации. |
| `.terraform.lock.hcl` | Фиксирует версии и контрольные суммы Terraform providers. |
| `.gitignore` | Исключает Terraform artifacts и локальные конфигурации из Main. |
| `modules/` | Вложенные Terraform-модули Foundation, Cluster и Jenkins Identity. |
| `scripts/fetch-kubernetes-jwks.sh` | Получает и проверяет Kubernetes JWKS перед активацией WIF. |
| `.generated/cluster-jwks.json` | Сгенерированный JWKS-файл, необходимый для публикации OIDC-ключей в Object Storage. |
| `.generated/local-main.tfplan` | Бинарный plan локального Terraform runner. Временный артефакт, не предназначен для хранения в Git. |

### 4.7.1. Модуль `main/modules/foundation/`

Модуль Foundation создаёт базовые ресурсы Yandex Cloud и сервисные аккаунты для Kubernetes и Jenkins.

| Файл | Назначение |
|---|---|
| `network.tf` | Создаёт VPC, Kubernetes-подсети и общую security group для внутреннего обмена трафиком между узлами. Для подсетей Kubernetes назначается маршрутная таблица через NAT. |
| `nat-network.tf` | Создаёт отдельную подсеть NAT/Bastion без назначения Kubernetes route table. |
| `nat-address.tf` | Создаёт публичный статический IPv4-адрес NAT-инстанса; защита от удаления зависит от `destroy_mode`. |
| `nat-instance.tf` | Создаёт NAT/Bastion VM, её ресурсы, диск, сетевой интерфейс, security groups и cloud-init с отдельным SSH-пользователем. |
| `nat-routes.tf` | Создаёт маршрутную таблицу с маршрутом по умолчанию через внутренний адрес NAT-инстанса. |
| `nat-security.tf` | Настраивает security group NAT/Bastion: SSH только из заданных административных CIDR, входящий HTTP и исходящий трафик. |
| `registry.tf` | Создаёт Yandex Container Registry проекта. |
| `csi-driver.tf` | Создаёт сервисный аккаунт Yandex Cloud CSI Driver, Lockbox Secret, IAM-привязку и авторизованный ключ, закрытая часть которого сохраняется в Lockbox. |
| `csi-driver-outputs.tf` | Возвращает ID CSI Service Account, Lockbox Secret и несекретные метаданные ключа. |
| `ycr-puller.tf` | Создаёт сервисный аккаунт для чтения образов из YCR, Lockbox Secret и IAM binding к Container Registry. |
| `ycr-puller-outputs.tf` | Возвращает идентификатор YCR puller, Lockbox Secret и несекретные метаданные ключа. |
| `foundation-contract.tf` | Формирует контракт Foundation для других модулей и Jenkins. Создаёт служебные Object Storage buckets и IAM-права на чтение/запись контракта, cluster state, Main State и JWKS в рамках предусмотренных сценариев. |
| `kubernetes-wif.tf` | При включённом `enable_jenkins_wif` публикует JWKS в Object Storage, создаёт OIDC federation и federated credential для Kubernetes ServiceAccount Jenkins. |
| `moved-wif.tf` | Содержит Terraform `moved` blocks для переноса адресов ранее созданных WIF-ресурсов при переходе к условному созданию через `count`, чтобы сохранить существующий State. |
| `variables.tf` | Описывает входные параметры сети, подсетей, NAT, YCR, CSI, Object Storage, Kubernetes OIDC и Jenkins WIF. |
| `outputs.tf` | Возвращает идентификаторы VPC, подсетей, security groups, Registry, NAT, Object Storage и WIF. |
| `versions.tf` | Объявляет требования к Terraform и Yandex provider для модуля. |
| `.generated/cluster-jwks.json` | Локальная копия сгенерированного JWKS в рабочем каталоге модуля; не является исходной конфигурацией. |

### 4.7.2. Модуль `main/modules/cluster/`

Модуль Cluster создаёт виртуальные машины Kubernetes и сетевые правила. Он получает от Foundation идентификаторы VPC, подсетей и NAT/Bastion, поэтому не дублирует создание базовой сети.

| Файл | Назначение |
|---|---|
| `compute.tf` | Создаёт VM Kubernetes по карте `nodes`, настраивает CPU/RAM, boot disk, зону, сетевой интерфейс и SSH public key. Настройки вторичных дисков и определённой CSI-метки исключены из Terraform drift через `lifecycle.ignore_changes`. |
| `data.tf` | Получает сведения о подсетях Foundation по их ID, чтобы выбрать зону и сеть для каждой VM. |
| `foundation-inputs.tf` | Принимает контракт Foundation в `var.foundation` и использует его как единый набор входных параметров. |
| `security-groups.tf` | Создаёт группы безопасности для административного SSH, публичного доступа к Kubernetes API/HTTP/HTTPS и Traefik NodePort. |
| `kubespray-inventory.tf` | Собирает список control-plane и worker VM из Terraform ресурсов и формирует output `kubespray_inventory` через `templatefile`. |
| `templates/kubespray-inventory.ini.tftpl` | Шаблон Ansible inventory. Формирует группы `kube_control_plane`, `etcd`, `kube_node`, `k8s_cluster` и `nat`, а также SSH ProxyJump через NAT/Bastion. |
| `outputs.tf` | Возвращает сведения об узлах, private/public IP, роли узла и параметры подключения через Bastion. |
| `variables.tf` | Описывает настройки VM Kubernetes, SSH, CIDR, порты, тип диска, образы и структуру `nodes`. |
| `versions.tf` | Объявляет требования к Terraform и Yandex provider. |

### 4.7.3. Модуль `main/modules/jenkins-identity/`

Модуль отвечает за IAM-идентичность Jenkins в отдельном каталоге Yandex Cloud. Он создаёт Jenkins Service Account и назначает ему роли для работы с Compute, VPC, Lockbox, Object Storage, Container Registry и Workload Identity. Отдельно Terraform Service Account получает необходимые права для настройки Jenkins Identity.

| Файл | Назначение |
|---|---|
| `main.tf` | Создаёт Jenkins Service Account и IAM binding для его операций в каталоге проекта и для взаимодействия с Terraform SA/WIF. |
| `variables.tf` | Принимает ID основного каталога, ID каталога Jenkins Identity, ID Terraform SA, имя, описание и labels. |
| `outputs.tf` | Возвращает ID каталога Jenkins Identity, Jenkins Service Account и Terraform Service Account. |
| `versions.tf` | Объявляет требования к Terraform и Yandex provider. |

## 4.8. Каталог `main/scripts/`

| Файл | Назначение |
|---|---|
| `fetch-kubernetes-jwks.sh` | После установки Kubernetes обращается к API, читает OIDC discovery document, сравнивает issuer с настроенным значением, получает `/openid/v1/jwks`, проверяет JSON и атомарно записывает файл в `main/.generated/cluster-jwks.json` с ограниченными правами доступа. Скрипт только читает публичную информацию API и не изменяет кластер. |

## 4.9. Каталог `scripts/`

| Файл | Назначение |
|---|---|
| `destroy-cloud-cleanup.sh` | Вспомогательный сценарий для полного и частичного Destroy. Восстанавливает необходимые временные IAM-права, получает идентификаторы из Terraform State, очищает образы Container Registry и выполняет проверки/завершающие операции при продолжении частичного удаления. Требует явное подтверждение `CONFIRM_DESTROY=destroy-devops-diploma`. |

## 4.10. Jenkins Infrastructure Pipeline

Корневой `Jenkinsfile` запускает Infrastructure Pipeline в Kubernetes namespace `jenkins` от ServiceAccount `jenkins-infra`. Для Pod используется ConfigMap `jenkins-wif-config`, Secret `jenkins-terraform-inputs` и projected ServiceAccount token с аудиторией `ycaud`.

Основные этапы Pipeline:

1. Получение исходного кода через `checkout scm`.
2. Установка `aws-cli`, `bash`, `curl`, `jq` и Terraform `1.12.0`; контрольная сумма Terraform проверяется до установки бинарного файла.
3. Вызов `ci/wif-terraform.sh plan`: обмен Kubernetes JWT на IAM token, получение временных backend credentials и выполнение Terraform Plan.
4. Вызов `ci/wif-terraform.sh apply`: повторная проверка сохранённого plan и его применение.
5. Удаление рабочего каталога Jenkins Agent в `post { always { deleteDir() } }`.

Pipeline отключает параллельные сборки и имеет ограничение времени выполнения. Он не создаёт Jenkins Job: сам Job настраивается вручную в Jenkins Web UI, а Jenkinsfile описывает только исполняемую Pipeline-логику.

---

# 5. Репозиторий `devops-diploma-kubernetes`

## 5.1. Назначение

Репозиторий содержит конфигурацию Kubernetes-кластера и автоматизацию его прикладной платформы. Kubespray устанавливает Kubernetes на VM, созданные Terraform, а Ansible управляет сетевыми настройками, доступом к Kubernetes API, CSI Driver, Traefik, Jenkins, мониторингом и первоначальным развёртыванием Demo App.

Отдельно хранятся Helm values и Kubernetes-манифесты, используемые Ansible-ролями и Jenkins. Для инфраструктурного Deploy этот репозиторий должен находиться рядом с `devops-diploma-infrastructure`, поскольку Makefile вызывает его playbook и скрипты по относительным путям.

## 5.2. Структура корневого каталога

| Файл / каталог | Назначение |
|---|---|
| `.ansible/` | Локальный runtime-каталог Ansible. Исключён из Git через `.gitignore`; не является частью исходной конфигурации. |
| `.gitignore` | Исключает Python virtualenv и cache, inventory, credentials, kubeconfig, ключи, Terraform artifacts, локальные Ansible-файлы и сгенерированный `admin.conf`. |
| `.gitmodules` | Объявляет `kubespray` как Git submodule с upstream URL `https://github.com/kubernetes-sigs/kubespray.git`. |
| `README.md` | Краткое описание репозитория, порядок получения submodule и первичного запуска платформы и Demo App. |
| `ansible/` | Конфигурация Ansible: inventory, playbook, роли, зависимости и вспомогательные скрипты. |
| `bootstrap-kubeconfig-tunnel.sh` | Копия скрипта из `ansible/scripts/bootstrap-kubeconfig-tunnel.sh`; обеспечивает получение локального kubeconfig и SSH-туннель к API. |
| `helm/` | Values-файлы Helm-релизов Jenkins и kube-prometheus-stack. |
| `kubespray/` | Git submodule с upstream-проектом Kubespray. Используется для установки Kubernetes и не является авторской копией Kubespray. |
| `rbac/` | Kubernetes RBAC-манифесты, необходимые для ограниченных операций Jenkins с Demo App. |
| `traefik/` | Helm values Traefik и Ingress-манифесты для приложения, Grafana и Jenkins. |

## 5.3. Каталог `ansible/`

### 5.3.1. Основные файлы

| Файл | Назначение |
|---|---|
| `README.md` | Инструкция по установке Ansible-зависимостей, настройке Terraform Main, запуску базовой платформы, первоначальному Deploy Demo App и мониторинга. |
| `ansible.cfg` | Настройки Ansible для проекта: inventory/roles/collections и параметры SSH-подключения к узлам. |
| `requirements.txt` | Python-библиотеки для Ansible-модулей Kubernetes и обработки YAML/JSON. |
| `requirements.yml` | Фиксированные версии Ansible Collections, которые требуются playbook и ролям. |

### 5.3.2. Каталог `ansible/inventory/yandex/`

В каталоге находятся настройки и inventory для Yandex Cloud. Inventory, содержащий фактические адреса и параметры подключения, формируется из Terraform output, поэтому его не следует редактировать вручную.

| Файл / каталог | Назначение |
|---|---|
| `inventory.ini` | Сгенерированный Ansible inventory для NAT/Bastion, control-plane, etcd и worker. Исключён из Git. |
| `artifacts/admin.conf` | Полученный от Kubespray административный kubeconfig. Содержит материал для аутентификации в Kubernetes; хранится только локально и не должен публиковаться. |
| `credentials/kubeadm_certificate_key.creds` | Служебные credentials Kubespray для работы с сертификатами. Не является публичной конфигурацией и не должен попадать в Git или README. |
| `group_vars/` | Групповые переменные Kubespray. |

#### `group_vars/all/`

| Файл | Назначение |
|---|---|
| `all.yml` | Общие параметры для всех узлов, включая системные настройки Kubespray, DNS/NTP и общие параметры окружения. |
| `containerd.yml` | Параметры containerd как используемого container runtime. |
| `etcd.yml` | Настройки etcd, используемые для control-plane кластера. |
| `offline.yml` | Параметры offline/локального сценария загрузки артефактов Kubespray. |
| `aws.yml`, `azure.yml`, `gcp.yml`, `hcloud.yml`, `huaweicloud.yml`, `oci.yml`, `openstack.yml`, `upcloud.yml`, `vsphere.yml`, `coreos.yml`, `cri-o.yml`, `docker.yml` | Наборы provider- и runtime-специфичных переменных, поставляемые/используемые Kubespray для других вариантов окружений. Наличие файла не означает, что соответствующий облачный provider или runtime используется в данном проекте. |

#### `group_vars/k8s_cluster/`

| Файл | Назначение |
|---|---|
| `k8s-cluster.yml` | Основные параметры Kubernetes: версия `1.36.4`, каталоги, настройки API и компонентов кластера, container runtime и сетевой plugin. |
| `addons.yml` | Включение и настройка дополнительных Kubernetes-компонентов, управляемых Kubespray. |
| `k8s-net-calico.yml` | Настройки CNI Calico; соответствует выбранному в проекте `kube_network_plugin: calico`. |
| `k8s-net-cilium.yml` | Альтернативный набор настроек Cilium. Не используется при текущем выборе Calico. |
| `k8s-net-custom-cni.yml` | Шаблон параметров произвольного CNI. Не используется при текущем выборе Calico. |
| `k8s-net-flannel.yml` | Альтернативная конфигурация Flannel. |
| `k8s-net-kube-ovn.yml` | Альтернативная конфигурация Kube-OVN. |
| `k8s-net-kube-router.yml` | Альтернативная конфигурация kube-router. |
| `k8s-net-macvlan.yml` | Альтернативная конфигурация macvlan. |

`group_vars/kube_control_plane.yml` содержит параметры, применяемые к группе control-plane узлов.

### 5.3.3. Каталог `ansible/playbooks/`

Playbook разделены по операциям: подготовка сети, установка компонентов, первоначальное развёртывание приложения, проверки и удаление.

| Playbook | Назначение |
|---|---|
| `network-preflight.yml` | Проверяет доступность SSH-портов соседних Kubernetes-узлов по внутренним адресам. |
| `verify-kubespray-vars.yml` | Проверяет эффективные настройки Kubespray: Kubernetes `1.36.4`, Calico, containerd, IPVS и заданные Pod/Service CIDR. |
| `configure-nat-egress.yml` | Настраивает на NAT Gateway постоянное MASQUERADE для исходящего трафика Kubernetes и проверяет отсутствие более широкой нежелательной NAT-записи. |
| `prepare-ipvs.yml` | Устанавливает `ipvsadm` и Keepalived, загружает модули IPVS, включает IPv4 forwarding и оставляет Keepalived остановленным до установки конфигурации. |
| `configure-ipvs-lb.yml` | Формирует конфигурацию Keepalived/IPVS из шаблона и проверяет её до запуска службы. |
| `activate-ipvs-lb.yml` | Проверяет доступность Traefik NodePort на Worker, запускает Keepalived и проверяет виртуальный IPVS-сервер и backend-узлы. |
| `prepare-rootless-buildkit.yml` | Настраивает sysctl на Kubernetes Worker для запуска Rootless BuildKit; проверяет значения `kernel.unprivileged_userns_clone`, `kernel.apparmor_restrict_unprivileged_userns` и `user.max_user_namespaces`. |
| `configure-kube-proxy-metrics.yml` | Настраивает endpoint метрик kube-proxy, обновляет ConfigMap и перезапускает соответствующий DaemonSet. |
| `prepare-application-namespaces.yml` | Создаёт Namespace `jenkins` и `devops-demo`. |
| `install-csi-driver.yml` | Вызывает роль `yandex_csi` для установки CSI Driver и StorageClass. |
| `install-traefik.yml` | Вызывает роль `traefik` для установки Traefik и проверки Deployment/Service/NodePort. |
| `configure-jenkins-wif.yml` | Подготавливает Kubernetes ServiceAccount, ConfigMap и Secret с входными параметрами Terraform Main для WIF Jenkins. |
| `install-jenkins.yml` | Вызывает роль `jenkins` для создания PVC, Secret администратора при первом запуске, Helm-релиза и Ingress Jenkins. |
| `install-monitoring.yml` | Вызывает роль `monitoring` для установки kube-prometheus-stack и публикации Grafana через Ingress. |
| `bootstrap-application-stack.yml` | Составной playbook, последовательно запускающий создание namespaces, CSI, Traefik, настройку/активацию IPVS, Jenkins WIF и Jenkins. Мониторинг устанавливается отдельно. |
| `configure-ycr-pull-secret.yml` | Вызывает роль `ycr_registry`, которая подготавливает Kubernetes Secret для загрузки приватных образов из YCR. |
| `deploy-demo-app.yml` | Вызывает роль `demo_app` для применения Service и Deployment Demo App. |
| `bootstrap-demo-app.yml` | Составной playbook первоначального развёртывания приложения: namespaces, YCR pull Secret и Demo App. Требует явно заданный опубликованный тег образа. |
| `test-csi-storage.yml` | Запускает изолированный тест постоянного хранилища Yandex Cloud CSI. |
| `cleanup-failed-csi-test.yml` | Удаляет только ресурсы изолированного CSI-теста после неудачного тестирования. |
| `destroy-jenkins-storage.yml` | Удаляет persistent storage Jenkins с проверками принадлежности PVC/PV и облачного диска, сохранением контрольной записи и подтверждением удаления физического диска. |
| `destroy-platform.yml` | Удаляет установленные Kubernetes-компоненты и связанные с ними проектные ресурсы в контролируемом порядке, сохраняя системные компоненты кластера. |

### 5.3.4. Каталог `ansible/roles/`

Роли содержат повторно используемую логику установки и настройки компонентов. В `defaults/main.yml` хранятся параметры по умолчанию, в `tasks/main.yml` — основной сценарий выполнения.

#### `roles/yandex_csi/`

Роль разворачивает Yandex Cloud CSI Driver, получает ключ из Lockbox, создаёт Kubernetes Secret и ConfigMap, устанавливает CSI manifests и StorageClass.

| Файл | Назначение |
|---|---|
| `defaults/main.yml` | Версия и commit CSI Driver, namespace, имена Secret/ConfigMap/driver, параметры Terraform outputs, StorageClass и изолированного storage-теста. |
| `tasks/main.yml` | Основной порядок: проверка предварительных условий, подготовка credentials, установка драйвера и StorageClass. |
| `tasks/prerequisites.yml` | Проверяет Terraform Main, outputs, Yandex CLI, kubeconfig и доступность Kubernetes API; извлекает ID каталога, Service Account и Lockbox Secret. |
| `tasks/credentials.yml` | Читает закрытый ключ из Lockbox, валидирует его, формирует JSON авторизованного ключа в памяти и создаёт/обновляет Kubernetes Secret и ConfigMap. Обработка чувствительных данных скрыта через `no_log`. |
| `tasks/deploy.yml` | Применяет RBAC и manifests CSI Driver, controller и node plugin, после чего проверяет регистрацию драйвера. |
| `tasks/storage.yml` | Создаёт и проверяет StorageClass `jenkins-network-hdd` с параметрами диска и `WaitForFirstConsumer`. |
| `tasks/storage_test.yml` | Создаёт изолированный namespace, PVC и Pod для проверки жизненного цикла persistent volume и сохранения данных. |
| `tasks/cleanup_storage_test.yml` | Проверяет принадлежность тестового namespace и удаляет ресурсы только изолированного CSI-теста. |
| `files/manifests/rbac.yaml` | Upstream Kubernetes RBAC для CSI Controller и Node plugin. |
| `files/manifests/driver.yaml` | Регистрирует CSI Driver в Kubernetes. |
| `files/manifests/controller.yaml` | Deployment CSI Controller. |
| `files/manifests/node.yaml` | DaemonSet CSI Node Plugin. |
| `templates/storage-class.yaml.j2` | Генерирует StorageClass Jenkins из параметров роли. |
| `templates/storage-test-class.yaml.j2` | Генерирует отдельный StorageClass для теста, с отдельной политикой удаления. |
| `templates/storage-test-pvc.yaml.j2` | Шаблон PVC изолированного storage-теста. |
| `templates/storage-test-pod.yaml.j2` | Шаблон тестового Pod для записи/чтения файла на persistent volume. |
| `README.md` | Фиксирует upstream-версию CSI Driver, commit, список manifests, локальные настройки и правила обращения с private key. |
| `UPSTREAM-LICENSE` | Лицензия исходного компонента CSI Driver. |

Для роли зафиксирован Yandex Cloud CSI Driver `v1.3.0` и upstream commit `c2b7668ab8c2eeb69af2101b3107ee3f85316c61`. Встроенный upstream StorageClass не используется: проект создаёт собственный StorageClass с `reclaimPolicy: Retain` для хранения Jenkins.

#### `roles/ycr_registry/`

Роль обеспечивает Kubernetes pull-доступ к приватному Yandex Container Registry.

| Файл | Назначение |
|---|---|
| `defaults/main.yml` | Настраивает registry endpoint, namespace приложения, имя pull Secret, Terraform outputs и kubeconfig. |
| `tasks/main.yml` | Выполняет prerequisites и настройку credentials. |
| `tasks/prerequisites.yml` | Проверяет Terraform Main, нужные outputs, Yandex CLI, kubeconfig и Namespace `devops-demo`; извлекает Lockbox и key metadata. |
| `tasks/credentials.yml` | Получает закрытый ключ из Lockbox, формирует JSON авторизованного ключа и Docker config, создаёт Kubernetes Secret `ycr-pull-secret` типа `kubernetes.io/dockerconfigjson`. |
| `README.md` | Документирует назначение роли, её outputs, параметры и пример запуска. |

#### `roles/demo_app/`

Роль выполняет первоначальное создание или повторное согласование ресурсов Demo App в Kubernetes. Манифесты берутся из соседнего репозитория `devops-demo-app`, а Registry ID — из Terraform Main.

| Файл | Назначение |
|---|---|
| `defaults/main.yml` | Задаёт namespace, имена Deployment/Service/container, pull Secret, ServiceAccount Jenkins, timeout rollout, путь к Terraform Main, манифестам и kubeconfig. Тег образа можно передать переменной `DEMO_APP_IMAGE_TAG`. |
| `tasks/main.yml` | Проверяет обязательный тег и входные данные, читает и проверяет манифесты, получает Registry ID из Terraform outputs, формирует image reference, создаёт Namespace, Role/RoleBinding, Service и Deployment, затем ожидает rollout и проверяет image/replicas. |

#### `roles/jenkins/`

Роль устанавливает Jenkins через Helm и обеспечивает постоянное хранилище для Jenkins home.

| Файл | Назначение |
|---|---|
| `defaults/main.yml` | Задаёт Helm chart и версию, namespace, PVC `jenkins-home`, StorageClass, размер диска, CSI driver, Ingress и имя Secret администратора. |
| `tasks/main.yml` | Проверяет параметры и values, создаёт PVC и Secret администратора при первом запуске, добавляет Helm repository, устанавливает/обновляет Jenkins, ожидает Bound PVC, проверяет PV/StatefulSet и создаёт Ingress. Существующий корректный Secret и PVC не пересоздаются без необходимости. |

#### `roles/traefik/`

Роль устанавливает Traefik и проверяет готовность ingress-трафика на Worker.

| Файл | Назначение |
|---|---|
| `defaults/main.yml` | Содержит Helm repository/chart, namespace, путь к `traefik/values.yaml`, timeout, ожидаемое количество replicas и NodePort. |
| `tasks/main.yml` | Добавляет Helm repository, устанавливает/обновляет Traefik, проверяет Deployment, расположение и готовность Pod, Service типа NodePort и доступность NodePort на каждом Worker. |

#### `roles/monitoring/`

Роль устанавливает стек Prometheus/Grafana на базе kube-prometheus-stack.

| Файл | Назначение |
|---|---|
| `defaults/main.yml` | Задаёт chart и версию, namespace, имя Secret администратора Grafana, путь к Helm values, kubeconfig, Terraform runner и перечень контролируемых workloads. |
| `tasks/main.yml` | Получает NAT public IP из Terraform outputs, определяет адрес Grafana, проверяет/создаёт Secret при первом запуске, устанавливает Helm release, проверяет готовность workloads и создаёт Ingress Grafana. |

### 5.3.5. Каталог `ansible/scripts/`

| Файл | Назначение |
|---|---|
| `generate-kubespray-inventory.sh` | Получает `kubespray_inventory` из Terraform Main output, записывает временный inventory, проверяет его средствами Ansible и Python (группы, узлы, адреса, SSH ProxyJump), а затем атомарно обновляет `inventory/yandex/inventory.ini`. Файл получает права `0600`. |
| `deploy-preflight.sh` | Комплексная проверка перед Deploy. Проверяет три Git-репозитория, Terraform Main, набор инструментов, Ansible environment, Terraform fmt/validate/plan, генерацию inventory, синтаксис playbook, SSH-подключения, внутреннюю сеть, настройки Kubespray и состояние Git. Terraform Apply и Destroy не запускает. |
| `bootstrap-kubeconfig-tunnel.sh` | Получает `admin.conf`, определяет NAT и Master из inventory, подготавливает SSH Agent и запускает SSH ProxyJump-туннель к Kubernetes API. Проверяет API и TLS, сохраняет предыдущий kubeconfig перед заменой и устанавливает новый файл с правами `0600`. Если kubeconfig уже работает, не меняет его и не останавливает существующий туннель. |

Файл `bootstrap-kubeconfig-tunnel.sh` в корне репозитория побайтно совпадает с `ansible/scripts/bootstrap-kubeconfig-tunnel.sh`. Это две копии одного сценария; основная логика находится в версии внутри `ansible/scripts/`, которую использует Makefile.

### 5.3.6. Каталог `ansible/templates/`

| Файл | Назначение |
|---|---|
| `keepalived-ipvs.conf.j2` | Jinja2-шаблон конфигурации Keepalived/IPVS на NAT Gateway. Формирует виртуальный сервис и список Worker backend на основании inventory. |

## 5.4. Каталог `helm/`

| Файл | Назначение |
|---|---|
| `helm/jenkins/values.yaml` | Конфигурация Helm chart Jenkins: версия Controller и inbound agent, ресурсы, nodeSelector, URL prefix `/jenkins`, существующий admin Secret, PVC `jenkins-home` и список плагинов с зафиксированными версиями. Среди плагинов присутствует `basic-branch-build-strategies`. |
| `helm/kube-prometheus-stack/values.yaml` | Конфигурация Prometheus, Alertmanager, Grafana, kube-state-metrics, node-exporter и Prometheus Operator; задаёт ресурсы, retention, scrape/evaluation intervals, storage и Grafana subpath. |

## 5.5. Каталог `rbac/`

| Файл | Назначение |
|---|---|
| `jenkins-app-deployer.yaml` | Создаёт Role и RoleBinding в namespace `devops-demo`, разрешающие ServiceAccount `jenkins-infra` читать Pod и обновлять Deployment/ReplicaSet. Полномочия ограничены namespace приложения. |

## 5.6. Каталог `traefik/`

| Файл | Назначение |
|---|---|
| `values.yaml` | Helm values Traefik: две реплики, IngressClass `traefik`, Service NodePort, порт HTTP `30080`, включённые Prometheus metrics и anti-affinity для размещения Pod на разных узлах. |
| `ingress-devops-demo.yaml` | Ingress для приложения в namespace `devops-demo`, направляющий HTTP-запросы к Service `devops-demo`. |
| `ingress-grafana.yaml` | Ingress для Grafana в namespace `monitoring` по пути `/grafana`. |
| `ingress-jenkins.yaml` | Ingress для Jenkins в namespace `jenkins` по пути `/jenkins`. |

## 5.7. Git submodule `kubespray/`

`kubespray/` подключён как submodule из `https://github.com/kubernetes-sigs/kubespray.git`. Версия submodule в составе проекта — `2.32.0`. Его исходный код поддерживается upstream-сообществом Kubernetes SIGs; проект использует его как готовый инструмент установки и сопровождения Kubernetes, а не как набор собственных playbook.

Основная точка входа для установки кластера — `cluster.yml`. Из Makefile она запускается с inventory, сформированным Terraform. Проектная конфигурация Kubespray находится в `ansible/inventory/yandex/`.

Назначение основных каталогов submodule:

| Каталог | Назначение |
|---|---|
| `.github/` | Шаблоны issue/PR, настройки GitHub и workflows самого Kubespray. |
| `contrib/` | Вспомогательные интеграции и примеры для облачных платформ и внешних систем. |
| `docs/` | Документация по установке, настройке и эксплуатации Kubespray. |
| `extra_playbooks/` | Дополнительные сценарии, не входящие в основной `cluster.yml`. |
| `inventory/` | Примеры inventory и переменных для разных платформ. Для этого проекта используется собственный inventory в `ansible/inventory/yandex/`. |
| `library/` | Дополнительные Ansible modules и plugins, необходимые Kubespray. |
| `logo/` | Изображения и графические материалы проекта Kubespray. |
| `meta/` | Метаданные Ansible collection и публикации Kubespray. |
| `playbooks/` | Основные playbook Kubespray для установки, обновления, масштабирования и обслуживания кластера. |
| `plugins/` | Плагины Ansible, используемые playbook и ролями Kubespray. |
| `roles/` | Основная реализация установки и настройки системных компонентов Kubernetes. |
| `scripts/` | Вспомогательные скрипты для сборки, генерации документации и обслуживания Kubespray. |
| `test-infra/` | Инструменты тестовой инфраструктуры самого Kubespray. |
| `tests/` | Тестовые сценарии, тестовые inventory и проверки различных ОС и конфигураций Kubernetes. |

В корне submodule находятся upstream-файлы `cluster.yml`, `scale.yml`, `upgrade-cluster.yml`, `upgrade_cluster.yml` и `ansible.cfg`, `README.md`, `CHANGELOG.md`, `CONTRIBUTING.md`, `LICENSE`, `RELEASE.md`, `Dockerfile`, `Vagrantfile` и конфигурации lint/CI. Их назначение относится к самому Kubespray и подробно описывается upstream-документацией. Внутренние 2 000+ файлов submodule не перечисляются по одному: они являются частью зафиксированной внешней зависимости и обновляются вместе с её ревизией, а не разрабатываются в рамках этого дипломного репозитория.

---

# 6. Репозиторий `devops-demo-app`

## 6.1. Назначение

Репозиторий содержит демонстрационное статическое веб-приложение на Nginx и полный цикл его сборки и доставки в Kubernetes. Версия приложения и SHA коммита подставляются в HTML во время сборки Docker-образа, поэтому на странице можно определить, какая версия и какой исходный коммит развёрнуты.

Jenkins Pipeline выполняет smoke test, получает доступ к Yandex Container Registry через WIF, собирает образ Rootless BuildKit и публикует его в Registry. Для Git-тегов релизного формата `vMAJOR.MINOR.PATCH` Pipeline дополнительно обновляет image существующего Deployment в Kubernetes и ожидает успешного rollout.

## 6.2. Структура репозитория

| Файл / каталог | Назначение |
|---|---|
| `.dockerignore` | Исключает `.git`, README, тесты, Kubernetes manifests, env-файлы и временные файлы из Docker build context. |
| `.gitignore` | Исключает env-файлы, зависимости и build output, логи, IDE-файлы, credentials, private keys и резервные копии. |
| `Dockerfile` | Собирает образ на базе `nginx:stable-alpine`, копирует `app/` в web root Nginx и заменяет `__APP_VERSION__` и `__BUILD_COMMIT__` build arguments. Открывает порт 80. |
| `Jenkinsfile` | Описывает Application CI/CD Pipeline: checkout, подготовку инструментов и версии, smoke test, WIF-аутентификацию к YCR, сборку/публикацию Rootless BuildKit и деплой релизных тегов. |
| `README.md` | Краткое описание приложения, структуры, сборки, тегирования, первоначального развёртывания и проверки. |
| `app/` | Исходники статической веб-страницы. |
| `k8s/` | Kubernetes manifests и Jinja2-шаблон Deployment для первоначального развёртывания приложения через Ansible. |
| `tests/` | Smoke test HTTP-ответа и информации о версии/сборке. |

## 6.3. Каталог `app/`

| Файл | Назначение |
|---|---|
| `index.html` | Статическая HTML-страница приложения на русском языке. Содержит поля `APP VERSION` и `BUILD COMMIT`, куда Dockerfile подставляет значения `APP_VERSION` и `BUILD_COMMIT`. Страница обслуживается Nginx. |

## 6.4. Каталог `k8s/`

| Файл | Назначение |
|---|---|
| `namespace.yaml` | Создаёт Namespace `devops-demo`. |
| `service.yaml` | Создаёт Service `devops-demo` типа ClusterIP на порту 80, направляющий трафик к контейнеру Nginx. |
| `deployment.yaml.j2` | Jinja2-шаблон Deployment `devops-demo` с двумя репликами, образом из YCR, pull Secret `ycr-pull-secret`, портом 80, resource requests/limits и readiness/liveness probes. Ansible подставляет Registry ID и опубликованный тег. |

## 6.5. Каталог `tests/`

| Файл | Назначение |
|---|---|
| `smoke-test.sh` | Запрашивает URL приложения через `curl`, проверяет HTML title, наличие полей версии и commit, а также соответствие ожидаемым `EXPECTED_VERSION` и `EXPECTED_BUILD`. По умолчанию использует `http://127.0.0.1:18080`. |

## 6.6. Application CI/CD Pipeline

`Jenkinsfile` использует Kubernetes Agent в namespace `jenkins` с ServiceAccount `jenkins-infra`. Pod содержит контейнер `tools` для тестов и аутентификации, а также контейнер `builder` на базе `moby/buildkit:v0.20.2-rootless`. Для builder используются выделенные ephemeral volumes под Docker config и BuildKit state.

Pipeline состоит из следующих этапов:

1. **Получение исходного кода.** Выполняется checkout, определяется полный SHA коммита.
2. **Подготовка инструментов и версии.** Устанавливаются Bash, curl, git, jq и Python; загружается `kubectl v1.36.4`. Для `main` задаются `APP_VERSION=dev-<short SHA>` и image tag `main-<short SHA>`. Для тега допускается только формат `vMAJOR.MINOR.PATCH`. Остальные ветки и некорректные теги пропускаются.
3. **Тестирование приложения.** Временная копия HTML получает версию и полный SHA, запускается локальный HTTP-сервер Python, затем `tests/smoke-test.sh` проверяет содержимое страницы.
4. **Аутентификация WIF для YCR.** Pipeline читает projected Kubernetes token, выполняет token exchange и формирует временный Docker config для `cr.yandex`. IAM token и промежуточные значения удаляются из переменных после использования.
5. **Сборка и публикация Docker-образа.** `buildctl-daemonless.sh` запускает Rootless BuildKit, передаёт build arguments и публикует образ `cr.yandex/<registry-id>/devops-demo:<tag>`.
6. **Деплой релизной версии в Kubernetes.** Только для валидного Git-тега Pipeline выполняет `kubectl set image` для `deployment/devops-demo` и ожидает `rollout status`.

Для ветки `main` Pipeline собирает и публикует образ с тегом `main-<12 символов SHA>`, но не выполняет автоматическое обновление Deployment. Первоначальный Deployment создаётся Ansible-ролью `demo_app` после публикации такого образа. Релизный Git-тег в формате `vMAJOR.MINOR.PATCH` приводит к обновлению уже созданного Deployment.

## 6.7. Первоначальное развёртывание и выпуск версии

Первоначальная установка выполняется из Kubernetes-репозитория после настройки Jenkins, WIF и YCR pull Secret. Для Ansible передаётся существующий тег уже опубликованного образа:

```bash
export DEMO_APP_IMAGE_TAG='main-<12-символьный-SHA>'

ansible-playbook playbooks/bootstrap-demo-app.yml \
  -e "demo_app_image_tag=$DEMO_APP_IMAGE_TAG"
```

Вместо тега `main-<12-символьный-SHA>` можно использовать опубликованный релизный тег `vMAJOR.MINOR.PATCH`.

Для выпуска новой версии создаётся и отправляется Git-тег, например:

```bash
git tag v1.0.0
git push origin v1.0.0
```

Jenkins проверяет формат тега, запускает smoke test, собирает и отправляет версионный образ, а затем обновляет контейнер `nginx` в существующем Deployment.

---

