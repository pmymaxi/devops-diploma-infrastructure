#!/usr/bin/env bash
# Запуск Terraform для cluster без постоянных TF_VAR_* в интерактивной оболочке.
set -Eeuo pipefail
umask 077

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
CLUSTER_DIR="$SCRIPT_DIR"
BOOTSTRAP_DIR="$(cd -- "$CLUSTER_DIR/.." && pwd -P)"
FOUNDATION_DIR="$BOOTSTRAP_DIR/foundation"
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
  plan|apply|validate|output|show|state|providers|migrate-state)
    ;;
  *)
    usage
    fail "Неподдерживаемая команда Terraform: $COMMAND"
    ;;
esac

for cmd in yc terraform python3 aws; do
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
bucket="$("$FOUNDATION_DIR/terraform.sh" output -raw cluster_state_bucket_name)" || fail "Не удалось получить cluster_state_bucket_name из Foundation state."

contract_bucket="$("$FOUNDATION_DIR/terraform.sh" output -raw foundation_contract_bucket_name)" || fail "Не удалось получить Foundation Contract bucket."
contract_key="$("$FOUNDATION_DIR/terraform.sh" output -raw foundation_contract_object_key)" || fail "Не удалось получить Foundation Contract object key."

[[ -n "$service_account_id" && -n "$bucket" && -n "$contract_bucket" && -n "$contract_key" ]] || fail "Один из обязательных outputs пуст."
[[ "$bucket" =~ ^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$ ]] || fail "Некорректное имя Cluster state bucket."
[[ "$contract_bucket" =~ ^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$ ]] || fail "Некорректное имя Foundation Contract bucket."
[[ "$contract_key" =~ ^[a-zA-Z0-9._/-]+$ ]] || fail "Некорректный ключ Foundation Contract."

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
contract_file=""

cleanup() {
  rm -f -- "$backend_config"
  if [[ -n "$contract_file" ]]; then
    rm -f -- "$contract_file"
  fi
}
trap cleanup EXIT

cat > "$backend_config" <<BACKEND
endpoints = {
  s3 = "$object_storage_endpoint"
}
bucket = "$bucket"
region = "$region"
key = "terraform.tfstate"
skip_region_validation = true
skip_credentials_validation = true
skip_requesting_account_id = true
skip_s3_checksum = true
BACKEND
chmod 600 "$backend_config"

# init не использует TF_VAR и не выполняет миграцию backend автоматически.
if [[ "$COMMAND" == "migrate-state" ]]; then
  [[ $# -eq 0 ]] || fail "Команда migrate-state не принимает аргументы."
  terraform -chdir="$CLUSTER_DIR" init -input=false -migrate-state -force-copy -backend-config="$backend_config" >&2
  echo "Cluster state migration command completed." >&2
  exit 0
fi

terraform -chdir="$CLUSTER_DIR" init -input=false -backend-config="$backend_config" >&2

# Contract скачивается только для операций plan/apply.
if [[ "$COMMAND" == "plan" || "$COMMAND" == "apply" ]]; then
  mkdir -p "$CLUSTER_DIR/.generated"
  contract_file="$(mktemp "$CLUSTER_DIR/.generated/foundation-contract.XXXXXX.json")"
  chmod 600 "$contract_file"

  aws s3api get-object \
    --bucket "$contract_bucket" \
    --key "$contract_key" \
    --endpoint-url "$object_storage_endpoint" \
    --region "$region" \
    "$contract_file" >/dev/null || fail "Не удалось скачать приватный Foundation Contract."

  python3 - "$contract_file" <<'PYVALIDATE' || fail "Foundation Contract не прошёл проверку структуры."
import json
import sys

required = {
    "vpc_id",
    "subnet_ids",
    "k8s_internal_security_group_id",
    "nat_instance_private_ip",
    "nat_instance_public_ip",
    "nat_instance_ssh_user",
    "vpc_cidr",
}

with open(sys.argv[1], encoding="utf-8") as stream:
    data = json.load(stream)

if not isinstance(data, dict) or set(data) != required:
    raise SystemExit("Unexpected Foundation Contract fields")

for key in required - {"subnet_ids"}:
    if not isinstance(data[key], str) or not data[key]:
        raise SystemExit(f"Invalid Contract field: {key}")

if not isinstance(data["subnet_ids"], dict) or not data["subnet_ids"]:
    raise SystemExit("Invalid subnet_ids")

if not all(isinstance(k, str) and isinstance(v, str) and v for k, v in data["subnet_ids"].items()):
    raise SystemExit("Invalid subnet_ids entries")
PYVALIDATE

  export TF_VAR_foundation_contract_json
  TF_VAR_foundation_contract_json="$(<"$contract_file")"
fi

case "$COMMAND" in
  plan)
    terraform -chdir="$CLUSTER_DIR" plan "$@" \
      -var="yc_zone=$zone" \
      -var="object_storage_bucket=$bucket" \
      -var="object_storage_region=$region"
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
