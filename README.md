# Дипломный практикум в Yandex.Cloud
 
## Дипломный проект "DevOps Diploma автоматизированное развёртывание инфраструктуры и Kubernetes"

Дипломный проект предназначен для развёртывания собственной Kubernetes инфраструктуры в Yandex Cloud и организации CI/CD для управления инфраструктурой и приложением. В проект входят Terraform конфигурации облачных ресурсов, Ansible и Kubespray для подготовки серверов и установки Kubernetes, а также Helm-релизы и Kubernetes манифесты для установки платформенных компонентов.
Развёртывание разделено на три Git-репозитория: инфраструктура и оркестрация Deploy, конфигурация Kubernetes платформы и демонстрационное приложение. 

- https://github.com/pmymaxi/devops-diploma-infrastructure
- https://github.com/pmymaxi/devops-diploma-kubernetes
- https://github.com/pmymaxi/devops-demo-app
  
Основное описание дипломного проекта размещено в каталоге [documentation/GENERAL.md](https://github.com/pmymaxi/devops-diploma-infrastructure/blob/main/documentation/GENERAL.md)

# Ручное развёртывание DevOps Diploma

Порядок развёртывания:

1. Подготовить Ansible и Kubespray на управляющей машине.
2. Развернуть Terraform Bootstrap.
3. Подготовить учётные данные для Terraform Main и S3 backend.
4. Развернуть Terraform Main и сформировать Ansible inventory.
5. Проверить SSH-доступ, подготовить Worker и установить Kubernetes через Kubespray.
6. Настроить kubeconfig, получить JWKS и включить Jenkins WIF.
7. Развернуть Kubernetes-платформу: namespaces, CSI, Traefik, NAT, IPVS, Monitoring и Jenkins.
8. Развернуть Demo App и настроить Jenkins Pipelines и GitHub Webhooks.

---

## 1. Подготовка управляющей машины для Ansible и Kubespray

- На первом этапе нам необходимо подготовить каталог, куда мы скачаем все три репозитория, например $HOME/devops-diploma-repos
- Выполним клонирование репозитории в созданный каталог:
```bash
git clone https://github.com/pmymaxi/devops-diploma-infrastructure.git
git clone https://github.com/pmymaxi/devops-diploma-kubernetes.git
git clone https://github.com/pmymaxi/devops-demo-app.git
```

### 1.1. Инициализировать Kubespray submodule

```bash
cd "$HOME/devops-diploma-repos/devops-diploma-kubernetes"
git submodule update --init --recursive
```

Kubespray подключён к проекту как Git submodule. Эта команда загружает его в рабочее дерево и инициализирует вложенные submodule. Без этого в каталоге `kubespray` не будет файлов, необходимых для установки Kubernetes.

### 1.2. Создать Python Virtual Environment

```bash
python3 --version
python3 -m venv "$HOME/.venvs/devops-diploma-kubespray-v2.32.0"
source "$HOME/.venvs/devops-diploma-kubespray-v2.32.0/bin/activate"

export ANSIBLE_COLLECTIONS_PATH="$HOME/.venvs/devops-diploma-kubespray-v2.32.0/collections"
export ANSIBLE_COLLECTIONS_SCAN_SYS_PATH=False
```

Создаётся отдельное Python-окружение для Ansible и Kubespray. Это позволяет зафиксировать зависимости проекта и не затрагивать системный Python и пакеты других приложений.

### 1.3. Установить Ansible и зависимости Kubespray

```bash
python -m pip install --upgrade pip
python -m pip install -r kubespray/requirements.txt
```

Устанавливаются версии Ansible и Python-библиотек, с которыми работает используемая версия Kubespray. Не рекомендуется устанавливать Kubespray зависимости в системный Python.

### 1.4. Установить зависимости Ansible-плейбуков проекта

```bash
python -m pip install -r ansible/requirements.txt
```

Это зависимости собственных playbook-ов проекта. Они устанавливаются отдельно от зависимостей Kubespray, поскольку проект и Kubespray могут использовать разные наборы Python-пакетов.

### 1.5. Установить Ansible Collections проекта

```bash
ansible-galaxy collection install \
  -r ansible/requirements.yml \
  -p "$HOME/.venvs/devops-diploma-kubespray-v2.32.0/collections"
```

Collections содержат дополнительные модули и плагины Ansible, которые используются playbook-ами. Они устанавливаются в каталог виртуального окружения, чтобы версии коллекций были доступны независимо от глобальной конфигурации Ansible.

### 1.6. Проверить установку

```bash
ansible --version
ansible-playbook --version
ansible-galaxy collection list
```

В выводе `ansible --version` должен отображаться Python из созданного virtual environment. Команда `collection list` должна показать коллекции, перечисленные в `ansible/requirements.yml`.

---

## 2. Terraform Bootstrap

Bootstrap разворачивается первым, поскольку он создаёт базовые ресурсы, необходимые для последующей работы Terraform Main: Terraform Service Account и S3 bucket для удалённого состояния Main.

### 2.1. Bootstrap и проверка доступа к Yandex Cloud

```bash
cd "$HOME/devops-diploma-repos/devops-diploma-infrastructure/bootstrap"
terraform version
yc iam whoami
```

`yc iam whoami` проверяет, под какой учётной записью сейчас работает Yandex Cloud CLI. На этом этапе используется личная авторизация администратора, от имени которого будет создан Bootstrap. Для последующих операций Main будет использоваться отдельный Terraform Service Account.

### 2.2. Получить IAM-токен для Terraform Provider

```bash
export YC_TOKEN="$(yc iam create-token)"
```

Переменная `YC_TOKEN` передаёт Terraform Provider временный IAM-токен текущей учётной записи. Токен не записывается в Terraform файлы и действует ограниченное время.

### 2.3. Инициализировать и развернуть Bootstrap
 Выполняем  в директории devops-diploma-infrastructure/bootstrap

```bash
terraform init

mkdir -p .generated
umask 077
terraform plan -out=.generated/bootstrap-manual.tfplan
terraform apply .generated/bootstrap-manual.tfplan
```

`terraform plan` формирует и сохраняет план изменений, а `terraform apply` применяет именно сохранённый план.

`.generated` хранит промежуточные результаты развёртывания: планы Terraform и полученные JWKS. Он отделяет автоматически создаваемые файлы от исходной Terraform-конфигурации. Данный каталог мы создаем самостоятельно. 

### 2.4. Получить идентификаторы из Bootstrap State

```bash
export TF_SA_ID="$(terraform output -raw terraform_service_account_id)"
export JENKINS_IDENTITY_FOLDER_ID="$(terraform output -raw jenkins_identity_folder_id)"

# Прочитаем и проверим Service Account и Jenkins Identity Folder
printf 'Terraform Service Account: %s\n' "$TF_SA_ID"
printf 'Jenkins Identity Folder: %s\n' "$JENKINS_IDENTITY_FOLDER_ID"
```

Значения берутся из outputs уже применённого Bootstrap State, а не копируются вручную из консоли. `TF_SA_ID` понадобится для выпуска IAM-токена и создания S3 Access Key. `JENKINS_IDENTITY_FOLDER_ID` передаётся в Terraform Main как входная переменная.

### 2.5. Создать Access Key для S3 backend

```bash
yc iam access-key create \
  --service-account-id "$TF_SA_ID" \
  --description "Terraform Main remote state" \
  --format yaml
```

Для доступа к Yandex Object Storage Terraform S3 backend использует пару S3 Access Key ID и Secret Key. Ключ создаётся для Terraform Service Account, а не для личной учётной записи. В выводе команды используй значение поля `key_id` как `AWS_ACCESS_KEY_ID`, а значение поля `secret` — как `AWS_SECRET_ACCESS_KEY`.

Создавать новый Access Key при каждом запуске инструкции не нужно. Если ключ уже создан и действует, используем его. При повторном создании старый ключ следует отозвать после проверки нового.

### 2.6. Передать S3 credentials в окружение

```bash
printf 'S3 Access Key ID: '
read -r AWS_ACCESS_KEY_ID

printf 'S3 Secret Access Key: '
read -r -s AWS_SECRET_ACCESS_KEY
printf '\n'

export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY
```

Переменные нужны именно S3 backend Terraform. Secret Key вводится без отображения на экране. Значения хранятся только в окружении текущего терминала и не попадают в историю команд. Рекомендую не закрывать этот терминал до окончания Terraform Main, либо повторить ввод ключей в новом терминале.

### 2.7. Получить IAM-токен от имени Terraform Service Account

```bash
export YC_TOKEN="$(yc iam create-token --impersonate-service-account-id "$TF_SA_ID")"
```

Теперь Terraform Provider будет обращаться к Yandex Cloud от имени Terraform Service Account. Это отделяет права, необходимые для развёртывания инфраструктуры, от личной учётной записи администратора.

---

## 3. Terraform Main

Terraform Main использует удалённый S3 State, созданный в Bootstrap. Важно перед `terraform init` передать обе независимые группы учётных данных: `AWS_ACCESS_KEY_ID` и `AWS_SECRET_ACCESS_KEY` для S3 backend, а `YC_TOKEN` для Yandex Provider.

### 3.1. Передать Bootstrap outputs в переменные Terraform Main

```bash
export TF_SA_ID="$(terraform -chdir="$HOME/devops-diploma-repos/devops-diploma-infrastructure/bootstrap" output -raw terraform_service_account_id)"
export JENKINS_IDENTITY_FOLDER_ID="$(terraform -chdir="$HOME/devops-diploma-repos/devops-diploma-infrastructure/bootstrap" output -raw jenkins_identity_folder_id)"

export TF_VAR_terraform_service_account_id="$TF_SA_ID"
export TF_VAR_jenkins_identity_folder_id="$JENKINS_IDENTITY_FOLDER_ID"

export YC_TOKEN="$(yc iam create-token --impersonate-service-account-id "$TF_SA_ID")"
```

Команда `terraform -chdir` запускает Terraform в указанном каталоге Bootstrap. Outputs передаются Main через `TF_VAR_*`, поэтому идентификаторы не приходится прописывать непосредственно в `.tf` файлах. IAM-токен выпускается от имени того же Service Account.

### 3.2. Создать SSH-ключ для Kubernetes узлов

```bash
ssh-keygen -t ed25519 -f "$HOME/.ssh/id_ed25519_k8s_nodes" -C "k8s-nodes"
```

Для ключа рекомендуется задать passphrase. Публичная часть ключа будет добавлена в создаваемые виртуальные машины, а приватная останется на управляющей машине. После создания необходимо проверить путь к публичному ключу в `main/personal.auto.tfvars`: должна использоваться соответствующая пара `id_ed25519_k8s_nodes` и `id_ed25519_k8s_nodes.pub`.

### 3.3. Выполнения развертывания инфраструктуры в каталоге Main

```bash
cd "$HOME/devops-diploma-repos/devops-diploma-infrastructure/main"
```

В `backend.hcl` должны быть указаны параметры S3 backend проекта. Для текущего проекта конфигурация имеет следующий вид:

```hcl
endpoints = {
  s3 = "https://storage.yandexcloud.net"
}

bucket = "devops-diploma-tfstate-112026"
region = "ru-central1"
key    = "main/terraform.tfstate"

skip_region_validation      = true
skip_credentials_validation = true
skip_requesting_account_id   = true
skip_s3_checksum             = true
use_lockfile                = true
```

`bucket` и `key` определяют место хранения Main State в Object Storage. Параметр `use_lockfile = true` включает блокировку удалённого состояния на время Terraform операций. Это важно, чтобы локальный запуск и Jenkins не могли одновременно менять один и тот же State.

### 3.4. Инициализировать Terraform Main

```bash
terraform init -backend-config=backend.hcl
```

На этом шаге Terraform подключается к S3 bucket, созданному Bootstrap, и настраивает рабочий каталог Main на использование удалённого State. Если команда завершается ошибкой `SignatureDoesNotMatch` или `AccessDenied`, сначала проверить S3 credentials и права Terraform Service Account.

### 3.5. Подготовить каталог для сохранённых планов

```bash
mkdir -p .generated
chmod 700 .generated
umask 077
```

Планы будут храниться отдельно от конфигурации.

### 3.6. Выполнить первый план Main без Jenkins WIF

```bash
terraform plan -var="enable_jenkins_wif=false" -out=.generated/main-manual.tfplan
```

При первом развёртывании `enable_jenkins_wif` устанавливается в `false`. На этом этапе создаются сетевые ресурсы, NAT, Registry, IAM и виртуальные машины, а Kubernetes ещё не установлен. Поэтому у Yandex Cloud пока нет JWKS Kubernetes, необходимого для настройки OIDC Federation.

### 3.7. Применить сохранённый план Main

```bash
terraform apply .generated/main-manual.tfplan
```

После успешного применения Main State будет расположен в S3 bucket. В дальнейшем локальный Terraform и Jenkins будут работать с этим же удалённым состоянием.

### 3.8. Сформировать Kubespray inventory напрямую из Terraform Output

```bash
mkdir -p "$HOME/devops-diploma-repos/ansible/inventory/yandex"
umask 077

terraform output -raw kubespray_inventory \
  > "$HOME/devops-diploma-repos/ansible/inventory/yandex/inventory.ini"

chmod 600 "$HOME/devops-diploma-repos/ansible/inventory/yandex/inventory.ini"
```

Inventory формируется из output Terraform Main. В данном варианте Terraform напрямую читает output из текущего Main State.

Файл содержит адреса узлов и параметры подключения, сформированные из Terraform. Права `600` ограничивают доступ к inventory текущим пользователем, поскольку в нём могут находиться внутренние адреса и параметры SSH-подключения.

### 3.9. Проверить структуру inventory

```bash
cd "$HOME/devops-diploma-repos/ansible"
export ANSIBLE_CONFIG="$PWD/ansible.cfg"

ansible-inventory -i inventory/yandex/inventory.ini --graph
```

В дереве inventory должны присутствовать группы:

- `kube_control_plane`
- `etcd`
- `kube_node`
- `k8s_cluster`
- `calico_rr`
- `nat`

Если отсутствует одна из ожидаемых групп или узлов, не нужно переходить к установке Kubernetes, сначала проверить output Terraform и сформированный файл `inventory.ini`.

---

## 4. SSH-доступ к узлам и подготовка Worker

### 4.1. Получить команду для SSH-туннеля к Kubernetes API

```bash
terraform -chdir="$HOME/devops-diploma-repos/devops-diploma-infrastructure/main" output -raw kubernetes_api_tunnel_command
```

Команда берётся из output Terraform Main. Она содержит актуальные адреса NAT и master узла, поэтому её не нужно собирать вручную.

Нужно открыть отдельное окно терминала, вставить туда полученную команду и оставить его открытым на время работы с Kubernetes API. SSH туннель перенаправляет локальный порт `16444` на порт `6443` Kubernetes API Server через NAT/Bastion. Порт API Server при этом не требуется открывать напрямую в интернет.

### 4.2. Подготовить SSH Agent

В основном терминале, в котором будут выполняться Ansible команды:

```bash
eval "$(ssh-agent -s)"
ssh-add "$HOME/.ssh/id_ed25519_k8s_nodes"
ssh-add -l
```

`ssh-agent` хранит разблокированный приватный ключ в памяти. После `ssh-add` Ansible и SSH могут использовать ключ без повторного ввода passphrase при каждом подключении.

### 4.3. Проверить SSH-доступ через Ansible

```bash
cd "$HOME/devops-diploma-repos/ansible"
export ANSIBLE_PRIVATE_KEY_FILE="$HOME/.ssh/id_ed25519_k8s_nodes"

ansible -i inventory/yandex/inventory.ini \
  kube_control_plane:kube_node \
  -m ping
```

Проверяются master и worker-узлы, входящие в группы `kube_control_plane` и `kube_node`. Параметры ProxyJump/SSH, сформированные в inventory, Ansible берёт из него, поэтому здесь не требуется повторно прописывать публичный IP NAT в `ProxyCommand`.

Если подключение не проходит, проверить состояние SSH туннеля/доступность NAT, SSH Agent, путь к приватному ключу и параметры подключения в inventory.

### 4.4. Подготовить Worker для Rootless BuildKit

```bash
cd "$HOME/devops-diploma-repos/ansible"
ansible-playbook playbooks/prepare-rootless-buildkit.yml
```

Playbook настраивает параметры операционной системы Kubernetes Worker, необходимые для запуска Rootless BuildKit. Это требуется для Demo App Pipeline: Jenkins сможет собирать контейнерные образы без privileged контейнеров и Docker-in-Docker.

Эту подготовку следует выполнить до запуска Pipeline сборки приложения. Playbook рассчитан на узлы, уже созданные Terraform и доступные по SSH.

---

## 5. Установка Kubernetes через Kubespray

### 5.1. Запуск установки кластера

```bash
cd "$HOME/devops-diploma-repos/kubespray"

ANSIBLE_PRIVATE_KEY_FILE="$HOME/.ssh/id_ed25519_k8s_nodes" \
ansible-playbook \
  -i ../ansible/inventory/yandex/inventory.ini \
  cluster.yml \
  -b -v
```

Kubespray устанавливает и настраивает Kubernetes на узлах, перечисленных в inventory. Параметр `-b` включает выполнение задач с повышением привилегий, а `-v` выводит подробный ход выполнения.

### 5.2. Настроить локальный kubeconfig и туннель

```bash
cd "$HOME/devops-diploma-repos/devops-diploma-kubernetes"
bash ansible/scripts/bootstrap-kubeconfig-tunnel.sh
```

Скрипт проекта выполняет локальную настройку доступа к Kubernetes API и kubeconfig после установки кластера.

### 5.3. Активировать kubeconfig и проверить кластер

```bash
export KUBECONFIG="$HOME/.kube/devops-diploma-selfhosted.yaml"
kubectl get nodes -o wide
kubectl cluster-info
```

`KUBECONFIG` указывает `kubectl`, какой файл использовать для подключения к кластеру. В выводе `kubectl get nodes` должны присутствовать control-plane и worker узлы. Перед настройкой WIF нужно проверить, что API Server доступен и узлы перешли в состояние `Ready`.

### 5.4. Получить Kubernetes JWKS

```bash
cd "$HOME/devops-diploma-repos"
bash "$HOME/devops-diploma-repos/devops-diploma-infrastructure/main/scripts/fetch-kubernetes-jwks.sh"
```

Скрипт получает OIDC Discovery Configuration и публичные ключи Kubernetes (JWKS), проверяет доступность API и соответствие issuer ожидаемому значению из конфигурации проекта. Результат сохраняется в `devops-diploma-infrastructure/main/.generated/cluster-jwks.json`.

JWKS нужен Yandex Cloud для проверки токенов, которые будут выпускаться Kubernetes Service Account. Пока Kubernetes не установлен и JWKS не получен.

---

## 6. Включение Jenkins Workload Identity Federation в Terraform Main

На первом этапе Terraform Main был применён с `enable_jenkins_wif=false`. Теперь Kubernetes уже установлен, JWKS получен, поэтому можно включить WIF.

### 6.1. Построить план включения WIF

```bash
terraform -chdir="$HOME/devops-diploma-repos/devops-diploma-infrastructure/main" plan \
  -var="enable_jenkins_wif=true" \
  -out="$HOME/devops-diploma-repos/devops-diploma-infrastructure/main/.generated/wif-manual.tfplan"
```

Terraform сравнивает текущее состояние Main с конфигурацией, в которой включён Jenkins WIF. На этапе проверки плана должны появиться ресурсы, относящиеся к загрузке JWKS, OIDC Federation и привязке учётных данных Kubernetes Service Account.

### 6.2. Применить план WIF

```bash
terraform -chdir="$HOME/devops-diploma-repos/devops-diploma-infrastructure/main" apply \
  "$HOME/devops-diploma-repos/devops-diploma-infrastructure/main/.generated/wif-manual.tfplan"
```

Применяется сохранённый план включения WIF. В результате Yandex Cloud получает JWKS, создаётся OIDC Federation и настраиваются необходимые связи между федерацией и Kubernetes Service Account.

### 6.3. Проверить Terraform outputs

```bash
terraform -chdir="$HOME/devops-diploma-repos/devops-diploma-infrastructure/main" output jenkins_wif_enabled
terraform -chdir="$HOME/devops-diploma-repos/devops-diploma-infrastructure/main" output jenkins_wif_federation_id
```

`jenkins_wif_enabled` должен иметь значение `true`, а `jenkins_wif_federation_id` содержать ID созданной федерации. Это подтверждает, что облачная часть WIF создана. Настройка Kubernetes Service Account выполняется отдельным Ansible playbook на следующих этапах.

---

## 7. Настройка Kubernetes-платформы

### 7.1. Подготовить окружение Ansible и kubeconfig

```bash
cd "$HOME/devops-diploma-repos/ansible"

export PATH="$HOME/.venvs/devops-diploma-kubespray-v2.32.0/bin:$PATH"
export ANSIBLE_CONFIG="$PWD/ansible.cfg"
export ANSIBLE_COLLECTIONS_PATH="$HOME/.venvs/devops-diploma-kubespray-v2.32.0/collections"
export ANSIBLE_COLLECTIONS_SCAN_SYS_PATH=False
export ANSIBLE_PRIVATE_KEY_FILE="$HOME/.ssh/id_ed25519_k8s_nodes"
export KUBECONFIG="$HOME/.kube/devops-diploma-selfhosted.yaml"
```

Переменные задают используемую версию Ansible, конфигурацию проекта, путь к установленным Collections, SSH-ключ и kubeconfig. Это избавляет от необходимости указывать одинаковые параметры при каждом запуске playbook-а.

### 7.2. Создать Namespaces `jenkins` и `devops-demo`

```bash
ansible-playbook playbooks/prepare-application-namespaces.yml
```

Playbook создаёт пространства имён, в которых будут размещаться Jenkins и Demo App. Разделение по namespace упрощает управление ресурсами, секретами, правами доступа и сетевыми объектами приложений.

### 7.3. Установить Yandex Cloud CSI Driver и StorageClass

```bash
ansible-playbook playbooks/install-csi-driver.yml
```

CSI Driver подключает Kubernetes к блочному хранилищу Yandex Cloud. StorageClass позволяет Kubernetes автоматически создавать PersistentVolume для приложений, которым нужны постоянные данные. В частности, Jenkins будет использовать постоянный том, чтобы его состояние не терялось при пересоздании Pod.

Проверить состояние CSI Pod и доступность StorageClass:

```bash
kubectl get pods -A | grep -i csi
kubectl get storageclass
```

### 7.4. Установить Traefik и IngressClass

```bash
ansible-playbook playbooks/install-traefik.yml
```

Traefik будет принимать HTTP/HTTPS-запросы и направлять их к сервисам внутри Kubernetes. Через Ingress будут публиковаться Jenkins, Grafana и Demo App. Playbook выполняется с параметрами подключения из inventory и SSH ключом, заданным в `ANSIBLE_PRIVATE_KEY_FILE`.

Проверить установку:

```bash
kubectl get pods -n traefik -o wide
kubectl get svc -n traefik
kubectl get ingressclass
```

### 7.5. Настроить NAT egress

```bash
ansible-playbook playbooks/configure-nat-egress.yml
```

Playbook настраивает исходящий сетевой доступ из Kubernetes в соответствии с сетевой схемой проекта. Это необходимо Pod-ам, которым требуется обращаться к внешним репозиториям и сервисам.

### 7.6. Подготовить IPVS

```bash
ansible-playbook playbooks/prepare-ipvs.yml
```

На этом этапе устанавливаются и подготавливаются компоненты IPVS на узлах, которые будут участвовать в балансировке.

### 7.7. Настроить балансировщик Keepalived и IPVS

```bash
ansible-playbook playbooks/configure-ipvs-lb.yml
```

Playbook формирует конфигурацию Keepalived и IPVS для распределения входящего трафика на Traefik NodePort `30080` двух Worker узлов. Keepalived отвечает за состояние виртуального адреса и переключение при отказе, а IPVS распределяет соединения между узлами.

### 7.8. Активировать Keepalived

```bash
ansible-playbook playbooks/activate-ipvs-lb.yml
```

После подготовки и проверки конфигурации запускается Keepalived. С этого момента входящий HTTP-трафик может распределяться между двумя Worker через настроенный балансировщик.

### 7.9. Развернуть Monitoring stack

Перед началом нужно задать пароль администратора Grafana:

```bash
printf 'Введите пароль Grafana (не менее 16 символов): '
read -r -s GRAFANA_ADMIN_PASSWORD
printf '\n'
export GRAFANA_ADMIN_PASSWORD
```

Затем запустить установку:

```bash
ansible-playbook playbooks/install-monitoring.yml
```

Playbook разворачивает стек мониторинга проекта. При первом запуске пароль передаётся через переменную окружения и используется для создания Kubernetes Secret. Сам пароль не хранится в командной строке и не записывается в репозиторий.

Проверить состояние компонентов:

```bash
kubectl get pods -A | grep -E 'prometheus|grafana|alertmanager|kube-state-metrics|node-exporter'
```

Prometheus и Alertmanager входят в состав kube-prometheus-stack. Отдельные Ingress для них в текущей конфигурации не создаются.

### 7.10. Настроить Jenkins WIF в Kubernetes

```bash
ansible-playbook playbooks/configure-jenkins-wif.yml
```

Playbook настраивает Kubernetes WIF необходимые Service Account и связанные с ними объекты. Этот этап выполняется после создания федерации в Yandex Cloud, чтобы настройки Kubernetes ссылались на уже существующую облачную конфигурацию.

### 7.11. Установить Jenkins Controller

Задать пароль администратора Jenkins:

```bash
printf 'Введите пароль Jenkins (не менее 16 символов): '
read -r -s JENKINS_ADMIN_PASSWORD
printf '\n'
export JENKINS_ADMIN_PASSWORD
```

Запустить установку:

```bash
ansible-playbook playbooks/install-jenkins.yml
```

Jenkins Controller устанавливается в namespace `jenkins`, использует постоянное хранилище через Yandex Cloud CSI и публикуется через Traefik Ingress. Пароль передаётся через переменную окружения.

Проверить запуск Jenkins:

```bash
kubectl get pods -n jenkins -o wide
kubectl get pvc -n jenkins
kubectl get ingress -n jenkins
kubectl describe ingress jenkins -n jenkins
```

Pod Jenkins должен перейти в состояние `Running` и быть готовым к работе. PVC должен быть привязан к PersistentVolume, а Ingress содержать адрес и правило маршрутизации для Jenkins.

---

## 8. Первоначальное развёртывание Demo App

### 8.1. Развернуть приложение из уже опубликованного образа

```bash
cd "$HOME/devops-diploma-repos/ansible"
export DEMO_APP_IMAGE_TAG="v1.0.8"

ansible-playbook playbooks/bootstrap-demo-app.yml
```

Playbook создаёт базовые Kubernetes ресурсы Demo App и использует тег образа, заданный в `DEMO_APP_IMAGE_TAG`. Указанный тег должен уже существовать в Yandex Container Registry.

### 8.2. Применить Ingress для Demo App

```bash
cd "$HOME/devops-diploma-repos"
kubectl apply -f traefik/ingress-devops-demo.yaml
kubectl get ingress -n devops-demo
```

Манифест Ingress применяется отдельно от `bootstrap-demo-app.yml`. Он создаёт правило Traefik, по которому входящие запросы направляются к сервису Demo App.

<img width="1904" height="890" alt="demo-1" src="https://github.com/user-attachments/assets/e4dd8e27-375d-46ca-b24e-d5dd8e178189" />

---

## 9. Настройка Jenkins и GitHub

Открыть Jenkins по адресу, который указан в Ingress. Вместо `<INGRESS_IP>` используй фактический адрес балансировщика/Ingress из своей инфраструктуры:

```text
http://<INGRESS_IP>/jenkins
```

### 9.1. Создать Multibranch Pipeline `devops-demo-app`

В Jenkins создать новую Item со следующими параметрами:

| Параметр | Значение |
|---|---|
| Имя Item | `devops-demo-app` |
| Тип | `Multibranch Pipeline` |
| Branch Sources | `GitHub` |
| Credentials | `Username with password` — учётные данные GitHub |
| Repository HTTPS URL | `https://github.com/pmymaxi/devops-demo-app.git` |
| Discover branches | `Exclude branches that are also filed as PRs` |
| Discover tags | Включить (`Add`) |
| Property strategy | `All branches get the same properties` |
| Tags — Ignore tags newer than | Оставить пустым |
| Tags — Ignore tags older than | `1` |
| Regular branches | Добавить |
| Build Configuration Mode | `by Jenkinsfile` |
| Script Path | `Jenkinsfile` |
| Scan Multibranch Pipeline Triggers | `Periodically if not otherwise run` — `5 minutes` |

Multibranch Pipeline самостоятельно обнаруживает ветки и Git теги репозитория и создаёт для них отдельные ветки сборки. Jenkins читает `Jenkinsfile` из соответствующей ветки или тега. Периодическое сканирование остаётся резервным механизмом обнаружения изменений, даже если GitHub Webhook временно недоступен.

### 9.2. Создать GitHub Webhook для Demo App

В репозитории `devops-demo-app` открыть `Settings` и добавить webhook с параметрами:

| Параметр | Значение |
|---|---|
| Payload URL | `http://<INGRESS_IP>/jenkins/github-webhook/` |
| Content type | `application/json` |
| Events | `Just the push event` |
| Active | Включено |

Webhook сообщает Jenkins о push-событиях в GitHub. Используй внешний адрес и путь Jenkins, доступные с GitHub.

<img width="1686" height="925" alt="G1" src="https://github.com/user-attachments/assets/9ecc8466-4443-44af-8f35-f11b95ec79d0" />
<img width="1846" height="887" alt="G2" src="https://github.com/user-attachments/assets/bb0dbce0-67aa-452d-adce-272a36d85797" />

### 9.3. Запустить Pipeline по новому Git тегу

Сначала проверим существующие теги, чтобы не создать повторно уже опубликованный:

```bash
cd "$HOME/devops-diploma-repos/devops-demo-app"
git fetch --tags
git tag --list
```

Создаем новый тег `v1.0.9`:

```bash
git tag -a v1.0.9 -m "Release v1.0.9"
git push origin v1.0.9
```

После push Jenkins должен получить событие Webhook, обнаружить новый тег и запустить соответствующую ветку Multibranch Pipeline.

<img width="1909" height="813" alt="j1" src="https://github.com/user-attachments/assets/26864ce1-84b6-4d80-b895-fae8c902d234" />

<img width="1914" height="1482" alt="j6" src="https://github.com/user-attachments/assets/de70d31b-809b-4cb3-bdd3-939827f3a3f0" />

<img width="1891" height="1482" alt="j7" src="https://github.com/user-attachments/assets/f37b30c4-2300-45b3-b239-f5a4c9dc34f6" />

<img width="1891" height="690" alt="j8" src="https://github.com/user-attachments/assets/c432d55d-eabf-49c3-815f-ab178cac3239" />


### 9.4. Создать Pipeline `devops-diploma-infrastructure`

В Jenkins создать отдельную Item:

| Параметр | Значение |
|---|---|
| Имя Item | `devops-diploma-infrastructure` |
| Тип | `Pipeline` |
| Definition | `Pipeline script from SCM` |
| SCM | `Git` |
| Repository URL | `https://github.com/pmymaxi/devops-diploma-infrastructure.git` |
| Credentials | `Username with password` — учётные данные GitHub |
| Branch Specifier | `*/main` |
| Script Path | `Jenkinsfile` |
| Build Trigger | `GitHub hook trigger for GITScm polling` |

Pipeline получает Jenkinsfile из ветки `main` репозитория Infrastructure. При push в `main` GitHub отправляет Webhook, после чего Jenkins запускает сборку. Terraform выполняется в Jenkins с использованием удалённого Main State, поэтому локальные операции Terraform и Pipeline должны работать с одним и тем же backend.

### 9.5. Создать GitHub Webhook для Infrastructure

В репозитории `devops-diploma-infrastructure` открыть `Settings` и добавить webhook с параметрами::

| Параметр | Значение |
|---|---|
| Payload URL | `http://<INGRESS_IP>/jenkins/github-webhook/` |
| Content type | `application/json` |
| Events | `Just the push event` |
| Active | Включено |


<img width="1749" height="898" alt="G1-infra" src="https://github.com/user-attachments/assets/6c7e8934-8db5-4694-9561-432b33f74dba" />

<img width="1872" height="633" alt="G2-infra" src="https://github.com/user-attachments/assets/97ec49a7-a4d8-495b-8bd8-13256e0749e3" />

### 9.6. Проверить Infrastructure Pipeline

Для первого запуска Pipeline `devops-diploma-infrastructure` можно выполнить `Build Now`. Проверить в консоле Pipeline, что Jenkins успешно получает репозиторий, загружает `Jenkinsfile`, использует нужные credentials и доходит до Terraform-этапов.

После успешного первого запуска проверим Webhook, для этого, добавим метку на NAT Instance.
В локальном репозитории $HOME/devops-diploma-repos/devops-diploma-infrastructure/main/modules/foundation/nat-instance.tf добавим lables `pipeline-test = "20261216"`

```tf
labels = merge(local.common_labels, {
  role          = "nat-bastion"
  pipeline-test = "20261216"
})
```
Отправляем изменение на GitHub

```bash
cd "$HOME/devops-diploma-repos/devops-diploma-infrastructure"

git add main/modules/foundation/nat-instance.tf

git commit -m "Проверить обновление меток NAT через Infrastructure Pipeline"

git push origin main
```
После push, проверим в консоле выполнение Pipeline `devops-diploma-infrastructure`
Проверим в Yandex Cloud

<img width="1898" height="690" alt="j-inf-2" src="https://github.com/user-attachments/assets/c3294462-8436-4a90-9f69-5b2508536384" />

<img width="1885" height="909" alt="j-inf-4" src="https://github.com/user-attachments/assets/e83f81eb-a1cf-415a-ad3f-8c64ee1065b8" />

<img width="1765" height="639" alt="y1" src="https://github.com/user-attachments/assets/7b9ee557-a4b8-4db2-9b1e-ee42cf0e843e" />

<img width="1772" height="609" alt="y2" src="https://github.com/user-attachments/assets/efa1b3d1-ca6c-47ed-a9b2-2944f8cca393" />


---

## 10. Проверка результата развёртывания

Проверка основных компонентов:

```bash
kubectl get nodes -o wide
kubectl get pods -A
kubectl get storageclass
kubectl get ingress -A
kubectl get pods -n jenkins -o wide
kubectl get pods -n devops-demo -o wide
```

На этом этапе должны быть доступны Kubernetes-узлы, системные компоненты, CSI/StorageClass, Traefik, Monitoring, Jenkins и Demo App.

## Grafana web dashboard

<img width="1826" height="4798" alt="grafana" src="https://github.com/user-attachments/assets/0a2832ea-2d55-49cc-9c88-2c703dfb82ec" />

---
