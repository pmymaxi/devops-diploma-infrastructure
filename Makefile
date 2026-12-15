# Главная точка управления Deploy проекта DevOps Diploma.
# Make связывает Terraform, Ansible и Kubespray, не дублируя их логику.

SHELL := /bin/bash
.SHELLFLAGS := -Eeuo pipefail -c
.ONESHELL:
.DEFAULT_GOAL := help
.NOTPARALLEL:

INFRA_DIR := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
WORKSPACE_DIR := $(abspath $(INFRA_DIR)/..)
K8S_DIR ?= $(WORKSPACE_DIR)/devops-diploma-kubernetes
ANSIBLE_DIR := $(K8S_DIR)/ansible
KUBESPRAY_DIR := $(K8S_DIR)/kubespray

BOOTSTRAP_DIR := $(INFRA_DIR)/bootstrap
MAIN_DIR := $(INFRA_DIR)/main
BOOTSTRAP_RUNNER := $(BOOTSTRAP_DIR)/terraform.sh
MAIN_RUNNER := $(MAIN_DIR)/terraform.sh
BOOTSTRAP_PLAN := $(BOOTSTRAP_DIR)/bootstrap.tfplan
MAIN_PLAN := $(MAIN_DIR)/.generated/local-main.tfplan
JWKS_FILE := $(MAIN_DIR)/.generated/cluster-jwks.json

# Локальная резервная копия Terraform State перед полным удалением.
DESTROY_RUN_ID := $(shell date +%Y%m%d-%H%M%S)
DESTROY_BACKUP_DIR ?= $(HOME)/.local/state/devops-diploma/backups/$(DESTROY_RUN_ID)
BOOTSTRAP_DESTROY_PREP_PLAN := $(BOOTSTRAP_DIR)/.generated/bootstrap-destroy-prep.tfplan
DESTROY_MANIFEST := $(DESTROY_BACKUP_DIR)/manifest.json
DESTROY_RESUME_MANIFEST := $(DESTROY_BACKUP_DIR)/resume-manifest.json
DESTROY_CLOUD_CLEANUP := $(INFRA_DIR)/scripts/destroy-cloud-cleanup.sh

KUBESPRAY_VENV ?= $(HOME)/.venvs/devops-diploma-kubespray-v2.32.0
KUBECONFIG ?= $(HOME)/.kube/devops-diploma-selfhosted.yaml
SSH_PRIVATE_KEY_PATH ?= $(HOME)/.ssh/id_ed25519_k8s_nodes
KUBE_API_LOCAL_PORT ?= 16444
WIF_ENABLED ?= false
CONFIRM_DESTROY ?=
export CONFIRM_DESTROY
.PHONY: destroy-confirm

INVENTORY_FILE := $(ANSIBLE_DIR)/inventory/yandex/inventory.ini

export PATH := $(KUBESPRAY_VENV)/bin:$(PATH)
export ANSIBLE_CONFIG := $(ANSIBLE_DIR)/ansible.cfg
export ANSIBLE_COLLECTIONS_PATH := $(KUBESPRAY_VENV)/collections
export ANSIBLE_COLLECTIONS_SCAN_SYS_PATH := False
export ANSIBLE_PRIVATE_KEY_FILE := $(SSH_PRIVATE_KEY_PATH)
export SSH_PRIVATE_KEY_PATH
export KUBECONFIG
export KUBE_API_LOCAL_PORT
export TF_MAIN_DIR := $(MAIN_DIR)
export TF_MAIN_RUNNER := $(MAIN_RUNNER)

.PHONY: help check-layout preflight preflight-local preflight-infra \
        bootstrap bootstrap-plan bootstrap-apply \
        infrastructure infrastructure-plan infrastructure-apply \
        inventory prepare-rootless-buildkit prepare-nat kubespray kubeconfig jwks wif \
        namespaces csi traefik ipvs monitoring jenkins-wif jenkins platform \
        verify deploy-infrastructure deploy-kubernetes \
        deploy-platform deploy deploy-existing status \
        destroy destroy-preflight destroy-backup destroy-kubernetes \
        destroy-main destroy-bootstrap destroy-verify destroy-cloud-prerequisites \
        destroy-main-resume-check destroy-main-resume-backup destroy-main-resume-plan \
        destroy-main-resume-sa-plan \
        destroy-main-resume-apply destroy-bootstrap-resume destroy-verify-resume

help: ## Показать доступные команды
	@printf '%s\n' \
	  'DevOps Diploma — управление развёртыванием' \
	  '' \
	  'Подготовка и Terraform:' \
	  '  make preflight                Короткая проверка локального окружения' \
  '  make preflight-local          Проверить локальное окружение и репозитории' \
	  '  make bootstrap-plan           Построить план Bootstrap' \
	  '  make bootstrap-apply          Применить сохранённый план Bootstrap' \
	  '  make bootstrap                Выполнить Bootstrap plan + apply' \
	  '  make infrastructure-plan      Построить план Terraform Main' \
	  '  make infrastructure-apply     Применить сохранённый план Terraform Main' \
	  '  make infrastructure           Выполнить Terraform Main plan + apply' \
	  '' \
	  'Kubernetes:' \
	  '  make inventory                Сформировать Kubespray inventory из Terraform outputs' \
	  '  make preflight-infra          Проверить доступность узлов и конфигурацию Kubespray' \
	  '  make prepare-rootless-buildkit Подготовить Worker для Rootless BuildKit' \
	  '  make prepare-nat              Настроить NAT egress и подготовить IPVS' \
	  '  make kubespray                Установить Kubernetes' \
	  '  make kubeconfig               Получить kubeconfig и поднять SSH-туннель' \
	  '  make jwks                    Получить и проверить Kubernetes JWKS' \
	  '  make wif                     Включить Jenkins WIF в Terraform Main' \
	  '' \
	  'Платформа и проверки:' \
	  '  make namespaces               Подготовить namespaces' \
	  '  make csi                      Установить Yandex Cloud CSI Driver' \
	  '  make traefik                  Установить Traefik и IngressClass' \
	  '  make ipvs                     Настроить и активировать IPVS/Keepalived' \
	  '  make monitoring               Установить Monitoring stack' \
	  '  make jenkins-wif              Настроить WIF ServiceAccount и Secret Jenkins' \
	  '  make jenkins                  Установить Jenkins' \
	  '  make platform                 Установить всю Kubernetes-платформу' \
	  '  make verify-platform          Проверить платформу без Demo App' \
          '  make verify                   Проверить Demo App после Jenkins Pipeline' \
	  '' \
	  'Составные сценарии:' \
	  '  make deploy-infrastructure    Bootstrap + Terraform Main + inventory' \
	  '  make deploy-kubernetes        Инфраструктура + Kubernetes + JWKS + WIF' \
	  '  make deploy-platform          Kubernetes + CSI + Traefik + Monitoring + Jenkins' \
	  '  make deploy                   Инфраструктура и платформа (без Demo App)' \
	  '  make deploy-existing          Повторный Deploy существующей инфраструктуры (WIF ON)' \
	  '  make destroy                  Полное удаление проекта из Kubernetes и Yandex Cloud' \
	  '  make status                   Показать текущее состояние Kubernetes' \
	  '' \
	  'Переменные:' \
	  '  WIF_ENABLED=false             Только для первичного пустого Main State' \
	  '  KUBECONFIG=...                Путь к kubeconfig (по умолчанию ~/.kube/devops-diploma-selfhosted.yaml)'

check-layout: ## Внутренняя проверка структуры проекта
	@test -d "$(K8S_DIR)/.git" || git -C "$(K8S_DIR)" rev-parse --git-dir >/dev/null 2>&1 || { echo "ОШИБКА: не найден Git-репозиторий $(K8S_DIR)" >&2; exit 1; }
	@test -x "$(BOOTSTRAP_RUNNER)" || { echo "ОШИБКА: не найден Bootstrap runner" >&2; exit 1; }
	@test -x "$(MAIN_RUNNER)" || { echo "ОШИБКА: не найден Main runner" >&2; exit 1; }
	@test -f "$(KUBESPRAY_DIR)/cluster.yml" || { echo "ОШИБКА: не найден Kubespray submodule; выполни git submodule update --init --recursive" >&2; exit 1; }
	@test -f "$(ANSIBLE_DIR)/scripts/deploy-preflight.sh" || { echo "ОШИБКА: не найден deploy-preflight.sh" >&2; exit 1; }
	@test -f "$(ANSIBLE_DIR)/scripts/generate-kubespray-inventory.sh" || { echo "ОШИБКА: не найден генератор inventory" >&2; exit 1; }
	@test -f "$(ANSIBLE_DIR)/playbooks/prepare-rootless-buildkit.yml" || { echo "ОШИБКА: не найден prepare-rootless-buildkit.yml" >&2; exit 1; }
	@echo "Структура инфраструктурного и Kubernetes-репозиториев проверена."

preflight: preflight-local ## Короткое имя локального preflight

preflight-local: check-layout ## Проверить локальные инструменты и файлы конфигурации
	for command in make git terraform yc jq curl python3 ssh ssh-add ssh-agent ssh-keygen kubectl helm ansible ansible-playbook ansible-inventory; do
	  command -v "$$command" >/dev/null 2>&1 || { echo "ОШИБКА: не найдена команда $$command" >&2; exit 1; }
	done
	@test -x "$(KUBESPRAY_VENV)/bin/ansible-playbook" || { echo "ОШИБКА: Ansible venv не найден: $(KUBESPRAY_VENV)" >&2; exit 1; }
	@test -r "$(BOOTSTRAP_DIR)/personal.auto.tfvars" || { echo "ОШИБКА: отсутствует bootstrap/personal.auto.tfvars" >&2; exit 1; }
	@test -r "$(BOOTSTRAP_DIR)/terraform.tfvars" || { echo "ОШИБКА: отсутствует bootstrap/terraform.tfvars" >&2; exit 1; }
	@test -r "$(MAIN_DIR)/backend.hcl" || { echo "ОШИБКА: отсутствует main/backend.hcl" >&2; exit 1; }
	@test -r "$(MAIN_DIR)/main.auto.tfvars.json" || { echo "ОШИБКА: отсутствует main/main.auto.tfvars.json" >&2; exit 1; }
	@test -r "$(MAIN_DIR)/personal.auto.tfvars" || { echo "ОШИБКА: отсутствует main/personal.auto.tfvars" >&2; exit 1; }
	@test -r "$(SSH_PRIVATE_KEY_PATH)" || { echo "ОШИБКА: не найден SSH private key: $(SSH_PRIVATE_KEY_PATH)" >&2; exit 1; }
	terraform version | sed -n '1p'
	yc version | sed -n '1p'
	ansible-playbook --version | sed -n '1p'
	kubectl version --client
	helm version --short
	git -C "$(INFRA_DIR)" diff --check
	git -C "$(K8S_DIR)" diff --check
	@echo "Локальный preflight завершён успешно. Terraform Apply не выполнялся."

bootstrap-plan: preflight-local ## Построить Terraform Bootstrap plan
	BOOTSTRAP_AUTH=operator "$(BOOTSTRAP_RUNNER)" plan -out="$(BOOTSTRAP_PLAN)"

bootstrap-apply: ## Применить ранее сохранённый Bootstrap plan
	@test -s "$(BOOTSTRAP_PLAN)" || { echo "ОШИБКА: сначала выполни make bootstrap-plan" >&2; exit 1; }
	BOOTSTRAP_AUTH=operator "$(BOOTSTRAP_RUNNER)" apply "$(BOOTSTRAP_PLAN)"

bootstrap: bootstrap-plan bootstrap-apply ## Выполнить Bootstrap plan + apply

infrastructure-plan: ## Построить Terraform Main plan
	@test "$(WIF_ENABLED)" = true -o "$(WIF_ENABLED)" = false || { echo "ОШИБКА: WIF_ENABLED должен быть true или false" >&2; exit 2; }
	current_wif="$$($(MAIN_RUNNER) output -raw jenkins_wif_enabled 2>/dev/null || true)"
	if [[ "$$current_wif" == true && "$(WIF_ENABLED)" == false ]]; then
	  echo "ОТКАЗ: в существующем Main State WIF уже включён. План с WIF OFF удалил бы активные WIF-ресурсы." >&2
	  echo "Для существующей инфраструктуры используй make infrastructure WIF_ENABLED=true." >&2
	  exit 2
	fi
	if [[ "$(WIF_ENABLED)" == true && ! -s "$(JWKS_FILE)" ]]; then
	  echo "ОШИБКА: для WIF_ENABLED=true отсутствует $(JWKS_FILE). Сначала разверни Kubernetes и выполни make jwks." >&2
	  exit 2
	fi
	"$(MAIN_RUNNER)" plan -var="enable_jenkins_wif=$(WIF_ENABLED)"

infrastructure-apply: ## Применить ранее сохранённый Terraform Main plan
	@test -s "$(MAIN_PLAN)" || { echo "ОШИБКА: сначала выполни make infrastructure-plan" >&2; exit 1; }
	"$(MAIN_RUNNER)" apply "$(MAIN_PLAN)"

infrastructure: infrastructure-plan infrastructure-apply ## Выполнить Terraform Main plan + apply

inventory: ## Сформировать Kubespray inventory из Main Terraform outputs
	"$(ANSIBLE_DIR)/scripts/generate-kubespray-inventory.sh"

preflight-infra: inventory ## Проверить готовность уже созданной инфраструктуры и узлов
	"$(ANSIBLE_DIR)/scripts/deploy-preflight.sh"

prepare-rootless-buildkit: preflight-infra ## Подготовить Worker для Rootless BuildKit
	cd "$(ANSIBLE_DIR)"
	ansible-playbook playbooks/prepare-rootless-buildkit.yml

prepare-nat: preflight-infra ## Подготовить NAT egress и IPVS модули на NAT Gateway
	cd "$(ANSIBLE_DIR)"
	ansible-playbook playbooks/configure-nat-egress.yml
	ansible-playbook playbooks/prepare-ipvs.yml

kubespray: ## Установить или привести Kubernetes к конфигурации Kubespray
	@test -s "$(INVENTORY_FILE)" || { echo "ОШИБКА: отсутствует inventory. Выполни make inventory" >&2; exit 1; }
	cd "$(KUBESPRAY_DIR)"
	ANSIBLE_CONFIG="$(KUBESPRAY_DIR)/ansible.cfg" \
	ANSIBLE_PRIVATE_KEY_FILE="$(SSH_PRIVATE_KEY_PATH)" \
	ansible-playbook -i "$(INVENTORY_FILE)" cluster.yml -b -v

kubeconfig: ## Получить admin.conf, проверить и установить kubeconfig через SSH-туннель
	ANSIBLE_INVENTORY_BIN="$(KUBESPRAY_VENV)/bin/ansible-inventory" \
	KUBECONFIG_TARGET="$(KUBECONFIG)" \
	SSH_PRIVATE_KEY_PATH="$(SSH_PRIVATE_KEY_PATH)" \
	KUBE_API_LOCAL_PORT="$(KUBE_API_LOCAL_PORT)" \
	"$(ANSIBLE_DIR)/scripts/bootstrap-kubeconfig-tunnel.sh"

jwks: ## Получить JWKS из Kubernetes API и проверить OIDC issuer
	"$(MAIN_DIR)/scripts/fetch-kubernetes-jwks.sh"

wif: ## Включить Jenkins WIF в Terraform Main после получения JWKS
	@test -s "$(JWKS_FILE)" || { echo "ОШИБКА: сначала выполни make jwks" >&2; exit 1; }
	"$(MAIN_RUNNER)" plan -var='enable_jenkins_wif=true'
	"$(MAIN_RUNNER)" apply "$(MAIN_PLAN)"

namespaces: ## Создать namespaces прикладных компонентов
	cd "$(ANSIBLE_DIR)"
	ansible-playbook playbooks/prepare-application-namespaces.yml

csi: ## Установить Yandex Cloud CSI Driver и StorageClass
	cd "$(ANSIBLE_DIR)"
	ansible-playbook playbooks/install-csi-driver.yml

traefik: ## Установить Traefik и IngressClass
	cd "$(ANSIBLE_DIR)"
	ansible-playbook playbooks/install-traefik.yml

ipvs: ## Настроить Keepalived/IPVS после проверки Traefik NodePort
	cd "$(ANSIBLE_DIR)"
	ansible-playbook playbooks/configure-ipvs-lb.yml
	ansible-playbook playbooks/activate-ipvs-lb.yml

monitoring: ## Установить Monitoring stack; пароль вводится только при создании Secret
	if ! kubectl --kubeconfig "$(KUBECONFIG)" -n monitoring get secret grafana-admin-credentials >/dev/null 2>&1; then
	  if [[ -z "$${GRAFANA_ADMIN_PASSWORD:-}" ]]; then
	    read -r -s -p 'Пароль Grafana (не менее 16 символов): ' GRAFANA_ADMIN_PASSWORD
	    printf '\n'
	    export GRAFANA_ADMIN_PASSWORD
	  fi
	fi
	trap 'unset GRAFANA_ADMIN_PASSWORD' EXIT
	cd "$(ANSIBLE_DIR)"
	ansible-playbook playbooks/install-monitoring.yml

jenkins-wif: wif ## Настроить ServiceAccount, ConfigMap и Secret для Jenkins WIF
	cd "$(ANSIBLE_DIR)"
	ansible-playbook playbooks/configure-jenkins-wif.yml

jenkins: jenkins-wif ## Установить Jenkins, PVC и Ingress
	if ! kubectl --kubeconfig "$(KUBECONFIG)" -n jenkins get secret jenkins-admin >/dev/null 2>&1; then
	  if [[ -z "$${JENKINS_ADMIN_PASSWORD:-}" ]]; then
	    read -r -s -p 'Пароль администратора Jenkins (не менее 16 символов): ' JENKINS_ADMIN_PASSWORD
	    printf '\n'
	    export JENKINS_ADMIN_PASSWORD
	  fi
	fi
	trap 'unset JENKINS_ADMIN_PASSWORD' EXIT
	cd "$(ANSIBLE_DIR)"
	ansible-playbook playbooks/install-jenkins.yml

platform: namespaces csi traefik ipvs monitoring jenkins ## Установить всю Kubernetes-платформу

verify-platform: ## Выполнить итоговые проверки Kubernetes и приложений
	kubectl --kubeconfig "$(KUBECONFIG)" get nodes -o wide
	kubectl --kubeconfig "$(KUBECONFIG)" get pods -A -o wide
	kubectl --kubeconfig "$(KUBECONFIG)" get ingress -A
	kubectl --kubeconfig "$(KUBECONFIG)" -n jenkins rollout status statefulset/jenkins --timeout=180s


verify: verify-platform ## Выполнить итоговые проверки Kubernetes и приложений
	kubectl --kubeconfig "$(KUBECONFIG)" -n devops-demo rollout status deployment/devops-demo --timeout=180s
status: ## Показать состояние Kubernetes без изменений ресурсов
	kubectl --kubeconfig "$(KUBECONFIG)" get nodes -o wide
	kubectl --kubeconfig "$(KUBECONFIG)" get pods -A -o wide
	kubectl --kubeconfig "$(KUBECONFIG)" get svc,ingress -A


# Полное удаление проекта. Все этапы выполняются строго последовательно.

destroy-confirm: ## Подтвердить запуск разрушительных операций
	@[[ "$(CONFIRM_DESTROY)" == "destroy-devops-diploma" ]] || { echo "ОТКАЗ: укажи CONFIRM_DESTROY=destroy-devops-diploma." >&2; exit 2; }; echo "Подтверждение разрушительных операций принято."

destroy-preflight: preflight-local ## Проверить готовность окружения к полному удалению
	@test -s "$(KUBECONFIG)" || { echo "ОШИБКА: отсутствует kubeconfig $(KUBECONFIG)" >&2; exit 1; }
	@test -s "$(ANSIBLE_DIR)/playbooks/destroy-jenkins-storage.yml" || { echo "ОШИБКА: отсутствует destroy-jenkins-storage.yml" >&2; exit 1; }
	@test -s "$(ANSIBLE_DIR)/playbooks/destroy-platform.yml" || { echo "ОШИБКА: отсутствует destroy-platform.yml" >&2; exit 1; }
	@echo "Проверка Kubernetes API и готовности узлов..."
	nodes_json="$$(kubectl --kubeconfig "$(KUBECONFIG)" get nodes -o json)"
	printf '%s\n' "$$nodes_json" | jq -e '(.items | length) > 0 and all(.items[]; any(.status.conditions[]?; .type == "Ready" and .status == "True"))' >/dev/null || { echo "ОШИБКА: не все узлы Kubernetes находятся в Ready." >&2; exit 1; }
	current_wif="$$("$(MAIN_RUNNER)" output -raw jenkins_wif_enabled)"
	[[ "$$current_wif" == true || "$$current_wif" == false ]] || { echo "ОШИБКА: не удалось определить состояние Jenkins WIF." >&2; exit 1; }
	if [[ "$$current_wif" == true && ! -s "$(JWKS_FILE)" ]]; then
	  echo "ОШИБКА: WIF включён, но отсутствует JWKS: $(JWKS_FILE)" >&2
	  exit 1
	fi
	bucket_name="$$("$(BOOTSTRAP_RUNNER)" output -raw state_bucket_name)"
	service_account_id="$$("$(BOOTSTRAP_RUNNER)" output -raw terraform_service_account_id)"
	folder_id="$$("$(MAIN_RUNNER)" output -raw folder_id)"
	[[ -n "$$bucket_name" && -n "$$service_account_id" && -n "$$folder_id" ]] || { echo "ОШИБКА: не удалось получить идентификаторы проекта из Terraform State." >&2; exit 1; }
	yc iam whoami >/dev/null
	cd "$(ANSIBLE_DIR)"
	ansible-playbook playbooks/destroy-jenkins-storage.yml --syntax-check
	ansible-playbook playbooks/destroy-platform.yml --syntax-check
	echo "Preflight полного удаления завершён успешно."
	echo "Folder ID: $$folder_id"
	echo "Main State bucket: $$bucket_name"
	echo "Terraform Service Account: $$service_account_id"
	echo "Jenkins WIF: $$current_wif"

destroy-backup: destroy-preflight ## Сохранить Terraform State и инвентаризацию перед удалением
	[[ "$(DESTROY_BACKUP_DIR)" == /* ]] || { echo "ОШИБКА: DESTROY_BACKUP_DIR должен быть абсолютным путём." >&2; exit 1; }
	[[ ! -e "$(DESTROY_BACKUP_DIR)" ]] || { echo "ОШИБКА: каталог резервной копии уже существует: $(DESTROY_BACKUP_DIR)" >&2; exit 1; }
	install -d -m 700 "$(DESTROY_BACKUP_DIR)"
	chmod 700 "$(DESTROY_BACKUP_DIR)"
	umask 077
	echo "Сохранение Bootstrap Terraform State..."
	"$(BOOTSTRAP_RUNNER)" state pull > "$(DESTROY_BACKUP_DIR)/bootstrap.tfstate"
	echo "Сохранение Main Terraform State..."
	"$(MAIN_RUNNER)" state pull > "$(DESTROY_BACKUP_DIR)/main.tfstate"
	jq -e '.lineage != null and .serial != null and (.resources | type == "array")' "$(DESTROY_BACKUP_DIR)/bootstrap.tfstate" >/dev/null
	jq -e '.lineage != null and .serial != null and (.resources | type == "array")' "$(DESTROY_BACKUP_DIR)/main.tfstate" >/dev/null
	kubectl --kubeconfig "$(KUBECONFIG)" get nodes -o json > "$(DESTROY_BACKUP_DIR)/kubernetes-nodes.json"
	helm list --all-namespaces --output json > "$(DESTROY_BACKUP_DIR)/helm-releases.json"
	bucket_name="$$("$(BOOTSTRAP_RUNNER)" output -raw state_bucket_name)"
	service_account_id="$$("$(BOOTSTRAP_RUNNER)" output -raw terraform_service_account_id)"
	folder_id="$$("$(MAIN_RUNNER)" output -raw folder_id)"
	current_wif="$$("$(MAIN_RUNNER)" output -raw jenkins_wif_enabled)"
	active_identity="$$(yc iam whoami)"
	jq -n \
	  --arg generated_at "$$(date --iso-8601=seconds)" \
	  --arg backup_dir "$(DESTROY_BACKUP_DIR)" \
	  --arg bucket_name "$$bucket_name" \
	  --arg service_account_id "$$service_account_id" \
	  --arg folder_id "$$folder_id" \
	  --arg active_identity "$$active_identity" \
	  --arg bootstrap_lineage "$$(jq -r '.lineage' "$(DESTROY_BACKUP_DIR)/bootstrap.tfstate")" \
	  --arg bootstrap_serial "$$(jq -r '.serial' "$(DESTROY_BACKUP_DIR)/bootstrap.tfstate")" \
	  --arg main_lineage "$$(jq -r '.lineage' "$(DESTROY_BACKUP_DIR)/main.tfstate")" \
	  --arg main_serial "$$(jq -r '.serial' "$(DESTROY_BACKUP_DIR)/main.tfstate")" \
	  --argjson jenkins_wif_enabled "$$current_wif" \
	  '{generated_at:$$generated_at,backup_dir:$$backup_dir,folder_id:$$folder_id,state_bucket_name:$$bucket_name,terraform_service_account_id:$$service_account_id,active_identity:$$active_identity,jenkins_wif_enabled:$$jenkins_wif_enabled,bootstrap:{lineage:$$bootstrap_lineage,serial:($$bootstrap_serial|tonumber)},main:{lineage:$$main_lineage,serial:($$main_serial|tonumber)}}' \
	  > "$(DESTROY_MANIFEST)"
	chmod 600 "$(DESTROY_BACKUP_DIR)"/*
	echo "Terraform State и инвентаризация сохранены:"
	echo "$(DESTROY_BACKUP_DIR)"
	ls -lh "$(DESTROY_BACKUP_DIR)"

destroy-kubernetes: destroy-confirm destroy-backup ## Удалить Jenkins storage и остальные Kubernetes-компоненты
	cd "$(ANSIBLE_DIR)"
	echo "========== УДАЛЕНИЕ JENKINS И CSI-ДИСКА =========="
	ansible-playbook playbooks/destroy-jenkins-storage.yml
	echo
	echo "========== УДАЛЕНИЕ ОСТАЛЬНОЙ ПЛАТФОРМЫ =========="
	ansible-playbook playbooks/destroy-platform.yml
	echo
	echo "Kubernetes cleanup завершён."

destroy-main: destroy-confirm destroy-kubernetes destroy-cloud-prerequisites ## Подготовить и полностью удалить Terraform Main
	wif_enabled="$$(jq -r '.jenkins_wif_enabled' "$(DESTROY_MANIFEST)")"
	[[ "$$wif_enabled" == true || "$$wif_enabled" == false ]] || { echo "ОШИБКА: некорректное состояние WIF в backup manifest." >&2; exit 1; }
	if [[ "$$wif_enabled" == true && ! -s "$(JWKS_FILE)" ]]; then
	  echo "ОШИБКА: JWKS исчез до подготовительного Main Apply." >&2
	  exit 1
	fi
	echo "========== MAIN PREPARATION APPLY =========="
	if "$(MAIN_RUNNER)" plan -var="enable_jenkins_wif=$$wif_enabled" -var="destroy_mode=true"; then
	  main_plan_rc=0
	else
	  main_plan_rc=$$?
	fi
	[[ "$$main_plan_rc" -eq 0 || "$$main_plan_rc" -eq 2 ]] || exit "$$main_plan_rc"
	"$(MAIN_RUNNER)" apply "$(MAIN_PLAN)"
	rm -f -- "$(MAIN_PLAN)"
	echo
	echo "========== MAIN DESTROY PLAN =========="
	"$(MAIN_RUNNER)" destroy-plan
	echo
	echo "========== MAIN DESTROY APPLY =========="
	"$(MAIN_RUNNER)" destroy-apply
	main_state_left="$$("$(MAIN_RUNNER)" state list)"
	[[ -z "$$main_state_left" ]] || { echo "ОШИБКА: Main State содержит ресурсы после Destroy:" >&2; printf '%s\n' "$$main_state_left" >&2; exit 1; }
	echo "Main State пуст."
	echo "========== CLEANUP TEMPORARY IAM BINDING =========="
	"$(DESTROY_CLOUD_CLEANUP)" finalize \
	  "$$(jq -r '.folder_id' "$(DESTROY_MANIFEST)")" \
	  "$$(jq -r '.terraform_service_account_id' "$(DESTROY_MANIFEST)")"
	echo "Временная IAM-привязка WIF удалена."

destroy-bootstrap: destroy-confirm destroy-main ## Подготовить и полностью удалить Terraform Bootstrap
	mkdir -p "$(BOOTSTRAP_DIR)/.generated"
	chmod 700 "$(BOOTSTRAP_DIR)/.generated"
	rm -f -- "$(BOOTSTRAP_DESTROY_PREP_PLAN)"
	echo "========== BOOTSTRAP PREPARATION PLAN =========="
	"$(BOOTSTRAP_RUNNER)" plan -input=false -lock-timeout=5m -var="destroy_mode=true" -out="$(BOOTSTRAP_DESTROY_PREP_PLAN)"
	echo
	echo "========== BOOTSTRAP PREPARATION APPLY =========="
	"$(BOOTSTRAP_RUNNER)" apply "$(BOOTSTRAP_DESTROY_PREP_PLAN)"
	rm -f -- "$(BOOTSTRAP_DESTROY_PREP_PLAN)"
	echo
	echo "========== BOOTSTRAP DESTROY PLAN =========="
	"$(BOOTSTRAP_RUNNER)" destroy-plan
	echo
	echo "========== BOOTSTRAP DESTROY APPLY =========="
	"$(BOOTSTRAP_RUNNER)" destroy-apply
	# После удаления Bootstrap SA и S3 bucket удалённый backend недоступен.
	test -s "$(DESTROY_BACKUP_DIR)/bootstrap.tfstate"
	jq -e '.lineage != null and .serial != null and (.resources | (type == "array" and length > 0))' "$(DESTROY_BACKUP_DIR)/bootstrap.tfstate" >/dev/null
	echo "Bootstrap Destroy успешно применён."
	echo "Локальная резервная копия Bootstrap State сохранена."

destroy-verify: destroy-bootstrap ## Проверить резервные копии и результат Terraform Destroy
	test -s "$(DESTROY_BACKUP_DIR)/bootstrap.tfstate"
	test -s "$(DESTROY_BACKUP_DIR)/main.tfstate"
	test -s "$(DESTROY_MANIFEST)"
	jq -e '.bootstrap.lineage != "" and .main.lineage != "" and .folder_id != "" and .state_bucket_name != "" and .terraform_service_account_id != ""' "$(DESTROY_MANIFEST)" >/dev/null
	echo "Оба Terraform State успешно сохранены и проверены."
	echo "Main Destroy проверен до удаления Bootstrap."
	echo "Bootstrap Destroy успешно применён; State bucket удалён."
	echo "Резервные копии оставлены без изменений: $(DESTROY_BACKUP_DIR)"

destroy: destroy-confirm destroy-verify ## Полностью удалить проект Kubernetes и Yandex Cloud
	@echo "Полное удаление проекта завершено."


# Составные цели перечислены явно, порядок выполнения задаётся здесь.
deploy-infrastructure: preflight-local bootstrap infrastructure inventory ## Развернуть базовую инфраструктуру Terraform

deploy-kubernetes: deploy-infrastructure preflight-infra prepare-rootless-buildkit prepare-nat kubespray kubeconfig jwks wif ## Развернуть Kubernetes и активировать WIF

deploy-platform: deploy-kubernetes platform ## Развернуть CSI, Traefik, Monitoring и Jenkins

deploy: deploy-platform verify-platform ## Развернуть инфраструктуру и Kubernetes-платформу; приложение запускается после публикации образа

# Для существующего кластера с уже включённым WIF. Не использовать для пустого Main State.
deploy-existing: ## Повторно выполнить Deploy для текущей инфраструктуры с WIF ON
	$(MAKE) deploy WIF_ENABLED=true


# Подготовка IAM и Container Registry перед Terraform Main Destroy.
destroy-cloud-prerequisites: destroy-confirm ## Восстановить необходимые права и очистить Container Registry
	"$(DESTROY_CLOUD_CLEANUP)" prepare "$(MAIN_RUNNER)" "$(BOOTSTRAP_RUNNER)"

# Проверка резервной копии перед продолжением частичного Destroy.
destroy-main-resume-check: ## Проверить резервную копию частичного Main Destroy
	test -s "$(DESTROY_RESUME_MANIFEST)" || { echo "ОШИБКА: резервная копия не найдена. Сначала выполни destroy-main-resume-backup." >&2; exit 1; }
	test -s "$(DESTROY_BACKUP_DIR)/main.tfstate"
	test -s "$(DESTROY_BACKUP_DIR)/bootstrap.tfstate"
	jq -e '.folder_id != "" and .terraform_service_account_id != "" and .main.lineage != "" and .bootstrap.lineage != ""' "$(DESTROY_RESUME_MANIFEST)" >/dev/null
	echo "Резервная копия найдена и проверена."

# Резервная копия текущего частичного State. Kubernetes API не требуется.
destroy-main-resume-backup: ## Сохранить State после частичного Main Destroy
	[[ ! -e "$(DESTROY_BACKUP_DIR)" ]] || { echo "ОШИБКА: каталог уже существует: $(DESTROY_BACKUP_DIR)" >&2; exit 1; }
	install -d -m 700 "$(DESTROY_BACKUP_DIR)"
	umask 077
	echo "Сохраняю текущий Bootstrap State..."
	"$(BOOTSTRAP_RUNNER)" state pull > "$(DESTROY_BACKUP_DIR)/bootstrap.tfstate"
	echo "Сохраняю текущий Main State..."
	"$(MAIN_RUNNER)" state pull > "$(DESTROY_BACKUP_DIR)/main.tfstate"
	jq -e '.lineage != null and .serial != null and (.resources | type == "array")' "$(DESTROY_BACKUP_DIR)/bootstrap.tfstate" >/dev/null
	jq -e '.lineage != null and .serial != null and (.resources | type == "array")' "$(DESTROY_BACKUP_DIR)/main.tfstate" >/dev/null
	main_state_left="$$("$(MAIN_RUNNER)" state list)"
	[[ -n "$$main_state_left" ]] || { echo "ОШИБКА: Main State уже пуст, резервная копия продолжения не требуется." >&2; exit 1; }
	folder_id="$$("$(MAIN_RUNNER)" output -raw folder_id)"
	tf_sa_id="$$("$(BOOTSTRAP_RUNNER)" output -raw terraform_service_account_id)"
	jq -n \
	  --arg generated_at "$$(date --iso-8601=seconds)" \
	  --arg backup_dir "$(DESTROY_BACKUP_DIR)" \
	  --arg folder_id "$$folder_id" \
	  --arg tf_sa_id "$$tf_sa_id" \
	  --arg main_lineage "$$(jq -r '.lineage' "$(DESTROY_BACKUP_DIR)/main.tfstate")" \
	  --arg main_serial "$$(jq -r '.serial' "$(DESTROY_BACKUP_DIR)/main.tfstate")" \
	  --arg bootstrap_lineage "$$(jq -r '.lineage' "$(DESTROY_BACKUP_DIR)/bootstrap.tfstate")" \
	  --arg bootstrap_serial "$$(jq -r '.serial' "$(DESTROY_BACKUP_DIR)/bootstrap.tfstate")" \
	  '{generated_at:$$generated_at,backup_dir:$$backup_dir,folder_id:$$folder_id,terraform_service_account_id:$$tf_sa_id,main:{lineage:$$main_lineage,serial:($$main_serial|tonumber)},bootstrap:{lineage:$$bootstrap_lineage,serial:($$bootstrap_serial|tonumber)}}' \
	  > "$(DESTROY_RESUME_MANIFEST)"
	chmod 600 "$(DESTROY_BACKUP_DIR)"/*
	echo "Частичный State сохранён:"
	echo "$(DESTROY_BACKUP_DIR)"

# Не запускает Kubernetes cleanup и подготовительный Main Apply.
destroy-main-resume-plan: destroy-confirm destroy-main-resume-check destroy-cloud-prerequisites ## Построить план продолжения Main Destroy
	main_state_left="$$("$(MAIN_RUNNER)" state list)"
	[[ -n "$$main_state_left" ]] || { echo "ОШИБКА: Main State уже пуст." >&2; exit 1; }
	echo "========== MAIN RESUME DESTROY PLAN =========="
	"$(MAIN_RUNNER)" destroy-plan

destroy-main-resume-sa-plan: destroy-confirm destroy-main-resume-check ## Восстановить право удаления Jenkins SA и построить план
	partial_state_file="$(DESTROY_BACKUP_DIR)/main-before-jenkins-sa-destroy.tfstate"
	[[ ! -e "$$partial_state_file" ]] || { echo "ОШИБКА: снимок уже существует: $$partial_state_file" >&2; exit 1; }
	"$(MAIN_RUNNER)" state pull > "$$partial_state_file"
	jq -e '
	  any(.resources[];
	    .module == "module.jenkins_identity"
	    and .type == "yandex_iam_service_account"
	    and .name == "jenkins"
	  )
	' "$$partial_state_file" >/dev/null
	chmod 600 "$$partial_state_file"
	"$(DESTROY_CLOUD_CLEANUP)" resume-jenkins-sa "$(MAIN_RUNNER)" "$(BOOTSTRAP_RUNNER)"
	echo
	echo "========== ПЛАН УДАЛЕНИЯ ОСТАВШИХСЯ РЕСУРСОВ MAIN =========="
	"$(MAIN_RUNNER)" destroy-plan

destroy-main-resume-apply: destroy-confirm destroy-main-resume-check ## Применить сохранённый план продолжения Main Destroy
	echo "========== MAIN RESUME DESTROY APPLY =========="
	"$(MAIN_RUNNER)" destroy-apply
	main_state_left="$$("$(MAIN_RUNNER)" state list)"
	[[ -z "$$main_state_left" ]] || { echo "ОШИБКА: Main State содержит ресурсы после Destroy:" >&2; printf '%s\n' "$$main_state_left" >&2; exit 1; }
	"$(DESTROY_CLOUD_CLEANUP)" finalize \
	  "$$(jq -r '.folder_id' "$(DESTROY_RESUME_MANIFEST)")" \
	  "$$(jq -r '.terraform_service_account_id' "$(DESTROY_RESUME_MANIFEST)")"
	echo "Main State пуст, временные IAM-права удалены."

# Bootstrap удаляется только после полного удаления Main.
destroy-bootstrap-resume: destroy-confirm destroy-main-resume-check ## Удалить Bootstrap после завершения Main Destroy
	main_state_left="$$("$(MAIN_RUNNER)" state list)"
	[[ -z "$$main_state_left" ]] || { echo "ОШИБКА: Main State не пуст. Сначала заверши Main Destroy." >&2; printf '%s\n' "$$main_state_left" >&2; exit 1; }
	mkdir -p "$(BOOTSTRAP_DIR)/.generated"
	chmod 700 "$(BOOTSTRAP_DIR)/.generated"
	rm -f -- "$(BOOTSTRAP_DESTROY_PREP_PLAN)"
	echo "========== BOOTSTRAP PREPARATION PLAN =========="
	"$(BOOTSTRAP_RUNNER)" plan -input=false -lock-timeout=5m -var="destroy_mode=true" -out="$(BOOTSTRAP_DESTROY_PREP_PLAN)"
	echo
	echo "========== BOOTSTRAP PREPARATION APPLY =========="
	"$(BOOTSTRAP_RUNNER)" apply "$(BOOTSTRAP_DESTROY_PREP_PLAN)"
	rm -f -- "$(BOOTSTRAP_DESTROY_PREP_PLAN)"
	echo
	echo "========== BOOTSTRAP DESTROY PLAN =========="
	"$(BOOTSTRAP_RUNNER)" destroy-plan
	echo
	echo "========== BOOTSTRAP DESTROY APPLY =========="
	"$(BOOTSTRAP_RUNNER)" destroy-apply
	# После удаления Bootstrap SA и S3 bucket удалённый backend недоступен.
	test -s "$(DESTROY_BACKUP_DIR)/bootstrap.tfstate"
	jq -e '.lineage != null and .serial != null and (.resources | (type == "array" and length > 0))' "$(DESTROY_BACKUP_DIR)/bootstrap.tfstate" >/dev/null
	echo "Bootstrap Destroy успешно применён."
	echo "Локальная резервная копия Bootstrap State сохранена."

destroy-verify-resume: destroy-main-resume-check ## Проверить локальные резервные копии после продолжения Destroy
	echo "Резервная копия Main State сохранена: $(DESTROY_BACKUP_DIR)/main.tfstate"
	echo "Резервная копия Bootstrap State сохранена: $(DESTROY_BACKUP_DIR)/bootstrap.tfstate"
	echo "Резервная копия оставлена без изменений."
