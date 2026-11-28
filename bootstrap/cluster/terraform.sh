#!/usr/bin/env bash
# Запуск Terraform для cluster без постоянных TF_VAR_* в интерактивной оболочке.
set -Eeuo pipefail
umask 077

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
CLUSTER_DIR="$SCRIPT_DIR"
BOOTSTRAP_DIR="$(cd -- "$CLUSTER_DIR/.." && pwd -P)"
PROJECT_TFVARS="$CLUSTER_DIR/project.auto.tfvars.json"
CREDENTIALS_FILE="${HOME}/.aws/credentials"

usage() {
  cat <<'USAGE'
Использование:
  ./terraform.sh plan [аргументы Terraform]
  ./terraform.sh apply [аргументы Terraform или путь к сохранённому plan]
  ./terraform.sh validate
  ./terraform.sh output [аргументы Terraform]
  ./terraform.sh show [аргументы Terraform]
  ./terraform.sh state [аргументы Terraform]
  ./terraform.sh providers [аргументы Terraform]
  ./terraform.sh fmt [аргументы Terraform]
  ./terraform.sh version

Примеры:
  ./terraform.sh plan
  ./terraform.sh plan -out=/tmp/cluster.tfplan
  ./terraform.sh apply /tmp/cluster.tfplan

Для apply без сохранённого plan Terraform запросит подтверждение.
Команда destroy намеренно заблокирована в этом wrapper.
USAGE
}

fail() {
  printf 'ERROR: %s\n' "$1" >&2
  exit 1
}

if [[ $# -lt 1 ]]; then
  usage
  exit 2
fi

COMMAND="$1"
shift

case "$COMMAND" in
  fmt)
    exec terraform -chdir="$CLUSTER_DIR" fmt "$@"
    ;;
  version)
    exec terraform version "$@"
    ;;
  destroy)
    fail "destroy заблокирован. Для удаления инфраструктуры используй отдельный осознанный процесс."
    ;;
  plan|apply|validate|output|show|state|providers)
    ;;
  *)
    usage
    fail "Неподдерживаемая команда Terraform: $COMMAND"
    ;;
esac

for cmd in yc terraform python3; do
  command -v "$cmd" >/dev/null 2>&1 || fail "Не найдена обязательная команда: $cmd"
done

[[ -r "$PROJECT_TFVARS" ]] || fail "Не найден файл конфигурации: $PROJECT_TFVARS"
[[ -r "$CREDENTIALS_FILE" ]] || fail "Не найден файл AWS credentials: $CREDENTIALS_FILE"
grep -q '^\[default\][[:space:]]*$' "$CREDENTIALS_FILE" || fail "В $CREDENTIALS_FILE отсутствует профиль [default]."

# Не допускаем влияния старых TF_VAR_* из ранее загруженного load-env.zsh.
while IFS='=' read -r env_name _; do
  case "$env_name" in
    TF_VAR_*) unset "$env_name" ;;
  esac
done < <(env)

# Динамические параметры из активного профиля Yandex Cloud CLI.
cloud_id="$(yc config get cloud-id 2>/dev/null)" || fail "Не удалось получить cloud-id из yc config."
folder_id="$(yc config get folder-id 2>/dev/null)" || fail "Не удалось получить folder-id из yc config."
zone="$(yc config get compute-default-zone 2>/dev/null)" || fail "Не удалось получить compute-default-zone из yc config."

[[ -n "$cloud_id" && -n "$folder_id" && -n "$zone" ]] || fail "В профиле yc не заданы cloud-id, folder-id или compute-default-zone."
[[ "$zone" =~ ^[a-z0-9-]+-[a-z]$ ]] || fail "Неожиданный формат зоны Yandex Cloud: $zone"
region="${zone%-*}"

# Outputs Bootstrap используются для IAM impersonation и доступа к S3 state.
service_account_id="$(terraform -chdir="$BOOTSTRAP_DIR" output -raw terraform_service_account_id)" || fail "Не удалось получить terraform_service_account_id из Bootstrap state."
bucket="$(terraform -chdir="$BOOTSTRAP_DIR" output -raw state_bucket_name)" || fail "Не удалось получить state_bucket_name из Bootstrap state."
foundation_state_key="$(terraform -chdir="$BOOTSTRAP_DIR" output -raw foundation_backend_key)" || fail "Не удалось получить foundation_backend_key из Bootstrap state."

[[ -n "$service_account_id" && -n "$bucket" && -n "$foundation_state_key" ]] || fail "Один из обязательных outputs Bootstrap пуст."
[[ "$bucket" =~ ^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$ ]] || fail "Некорректный формат имени S3 bucket из Bootstrap output."
[[ "$foundation_state_key" =~ ^[a-zA-Z0-9._/-]+$ ]] || fail "Некорректный формат ключа Foundation state."

object_storage_endpoint="$(python3 - "$PROJECT_TFVARS" <<'PY'
import json
import sys
with open(sys.argv[1], encoding="utf-8") as stream:
    data = json.load(stream)
value = data.get("object_storage_endpoint", "")
if not isinstance(value, str) or not value.startswith("https://"):
    raise SystemExit("object_storage_endpoint must be an https URL")
print(value)
PY
)" || fail "Не удалось прочитать object_storage_endpoint из project.auto.tfvars.json."
[[ "$object_storage_endpoint" =~ ^https://[A-Za-z0-9.-]+(:[0-9]+)?$ ]] || fail "Некорректный object_storage_endpoint в project.auto.tfvars.json."

# Токен существует только в окружении этого процесса и его дочерних процессов.
token="$(yc iam create-token --impersonate-service-account-id "$service_account_id")" || fail "Не удалось получить IAM token для сервисного аккаунта Terraform. Проверь права impersonation."
[[ -n "$token" ]] || fail "Yandex Cloud вернул пустой IAM token."

# Убираем возможные credentials из окружения и используем выбранный файл AWS profile.
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
export AWS_PROFILE="default"
export AWS_SHARED_CREDENTIALS_FILE="$CREDENTIALS_FILE"
export AWS_SDK_LOAD_CONFIG=1
export YC_CLOUD_ID="$cloud_id"
export YC_FOLDER_ID="$folder_id"
export YC_TOKEN="$token"
unset token

backend_config="$(mktemp "${TMPDIR:-/tmp}/devops-diploma-cluster-backend.XXXXXX.hcl")"
cleanup() {
  rm -f -- "$backend_config"
}
trap cleanup EXIT

cat > "$backend_config" <<BACKEND
endpoints = {
  s3 = "$object_storage_endpoint"
}
bucket = "$bucket"
region = "$region"
key = "cluster/terraform.tfstate"
skip_region_validation = true
skip_credentials_validation = true
skip_requesting_account_id = true
skip_s3_checksum = true
BACKEND
chmod 600 "$backend_config"

# init не использует TF_VAR и не выполняет миграцию backend автоматически.
terraform -chdir="$CLUSTER_DIR" init -input=false -backend-config="$backend_config" >&2

case "$COMMAND" in
  plan)
    terraform -chdir="$CLUSTER_DIR" plan "$@" \
      -var="yc_zone=$zone" \
      -var="object_storage_bucket=$bucket" \
      -var="object_storage_region=$region" \
      -var="foundation_state_key=$foundation_state_key"
    ;;
  apply)
    # Применять можно только заранее сформированный и проверенный plan-файл.
    [[ $# -eq 1 ]] || fail "Для apply укажи ровно один абсолютный путь к сохранённому plan-файлу."
    [[ "$1" == /* ]] || fail "Для apply используй абсолютный путь к plan-файлу."
    [[ -f "$1" ]] || fail "Plan-файл не найден: $1"
    terraform -chdir="$CLUSTER_DIR" apply "$1"
    ;;
  state)
    case "${1:-}" in
      list|show|pull)
        terraform -chdir="$CLUSTER_DIR" state "$@"
        ;;
      *)
        fail "Через wrapper разрешены только read-only команды state: list, show, pull."
        ;;
    esac
    ;;
  *)
    terraform -chdir="$CLUSTER_DIR" "$COMMAND" "$@"
    ;;
esac
