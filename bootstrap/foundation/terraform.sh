#!/usr/bin/env bash
# Unified Terraform runner for the Yandex Cloud foundation root module.
# No persistent TF_VAR_* exports are required.
set -Eeuo pipefail
umask 077

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
FOUNDATION_DIR="$SCRIPT_DIR"
BOOTSTRAP_DIR="$(cd -- "$FOUNDATION_DIR/.." && pwd -P)"
FOUNDATION_TFVARS="$FOUNDATION_DIR/foundation.auto.tfvars.json"
PERSONAL_TFVARS="$FOUNDATION_DIR/personal.auto.tfvars"
CREDENTIALS_FILE="${HOME}/.aws/credentials"

usage() {
  cat <<'USAGE'
Использование:
  ./terraform.sh plan [аргументы Terraform]
  ./terraform.sh apply /absolute/path/to/checked.tfplan
  ./terraform.sh validate
  ./terraform.sh output [аргументы Terraform]
  ./terraform.sh show [аргументы Terraform]
  ./terraform.sh state list|show|pull [аргументы Terraform]
  ./terraform.sh providers
  ./terraform.sh fmt [аргументы Terraform]
  ./terraform.sh version

Примеры:
  ./terraform.sh validate
  ./terraform.sh plan -out=/tmp/foundation.tfplan
  ./terraform.sh show /tmp/foundation.tfplan
  ./terraform.sh apply /tmp/foundation.tfplan

Для apply разрешён только заранее сохранённый plan по абсолютному пути.
Команда destroy намеренно заблокирована.
USAGE
}

fail() {
  printf 'ERROR: %s\n' "$1" >&2
  exit 1
}

[[ $# -ge 1 ]] || { usage; exit 2; }
COMMAND="$1"
shift

case "$COMMAND" in
  fmt)
    exec terraform -chdir="$FOUNDATION_DIR" fmt "$@"
    ;;
  version)
    exec terraform version "$@"
    ;;
  destroy)
    fail "destroy заблокирован. Для удаления инфраструктуры используй отдельный осознанный процесс."
    ;;
  plan|apply|plan-owner|apply-owner|validate|output|show|state|providers|untaint)
    ;;
  *)
    usage
    fail "Неподдерживаемая команда Terraform: $COMMAND"
    ;;
esac

for cmd in yc terraform python3; do
  command -v "$cmd" >/dev/null 2>&1 || fail "Не найдена обязательная команда: $cmd"
done

[[ -r "$FOUNDATION_TFVARS" ]] || fail "Не найден файл конфигурации: $FOUNDATION_TFVARS"
[[ -r "$PERSONAL_TFVARS" ]] || fail "Не найден персональный файл конфигурации: $PERSONAL_TFVARS"
[[ -r "$CREDENTIALS_FILE" ]] || fail "Не найден файл AWS credentials: $CREDENTIALS_FILE"
grep -q '^\[default\][[:space:]]*$' "$CREDENTIALS_FILE" || fail "В $CREDENTIALS_FILE отсутствует профиль [default]."

# Do not let variables from a previously sourced shell script override tfvars.
while IFS='=' read -r env_name _; do
  case "$env_name" in
    TF_VAR_*) unset "$env_name" ;;
  esac
done < <(env)

# Read non-secret backend settings from the local foundation tfvars file.
config_json="$(python3 - "$FOUNDATION_TFVARS" <<'PY'
import json
import re
import sys

path = sys.argv[1]
with open(path, encoding="utf-8") as stream:
    data = json.load(stream)

if not isinstance(data, dict):
    raise SystemExit("foundation.auto.tfvars.json must contain a JSON object")

zone = data.get("default_zone")
endpoint = data.get("object_storage_endpoint")

if not isinstance(zone, str) or not re.fullmatch(r"[a-z0-9-]+-[a-z]", zone):
    raise SystemExit("default_zone is missing or has an invalid Yandex Cloud zone format")
if not isinstance(endpoint, str) or not re.fullmatch(r"https://[A-Za-z0-9.-]+(?::[0-9]+)?", endpoint):
    raise SystemExit("object_storage_endpoint must be a valid HTTPS endpoint")

print(json.dumps({"zone": zone, "endpoint": endpoint}))
PY
)" || fail "Не удалось прочитать backend settings из foundation.auto.tfvars.json."

zone="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["zone"])' <<<"$config_json")"
object_storage_endpoint="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["endpoint"])' <<<"$config_json")"
region="${zone%-*}"

# Bootstrap uses local state. Its outputs are the source of truth for bucket and key.
service_account_id="$(terraform -chdir="$BOOTSTRAP_DIR" output -raw terraform_service_account_id)" || fail "Не удалось получить terraform_service_account_id из Bootstrap state."
bucket="$(terraform -chdir="$BOOTSTRAP_DIR" output -raw state_bucket_name)" || fail "Не удалось получить state_bucket_name из Bootstrap state."
foundation_state_key="$(terraform -chdir="$BOOTSTRAP_DIR" output -raw foundation_backend_key)" || fail "Не удалось получить foundation_backend_key из Bootstrap state."

[[ -n "$service_account_id" && -n "$bucket" && -n "$foundation_state_key" ]] || fail "Один из обязательных outputs Bootstrap пуст."
[[ "$bucket" =~ ^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$ ]] || fail "Некорректное имя S3 bucket из Bootstrap output."
[[ "$foundation_state_key" =~ ^[a-zA-Z0-9._/-]+$ ]] || fail "Некорректный ключ Foundation state из Bootstrap output."

# IAM token exists only in this process tree and is never written to disk.
if [[ "$COMMAND" == "plan-owner" || "$COMMAND" == "apply-owner" ]]; then
  token="$(yc iam create-token)" || fail "Не удалось получить IAM token активной учётной записи Cloud Owner."
else
  token="$(yc iam create-token --impersonate-service-account-id "$service_account_id")" || fail "Не удалось получить IAM token для сервисного аккаунта Terraform. Проверь права impersonation."
fi
[[ -n "$token" ]] || fail "Yandex Cloud вернул пустой IAM token."

# Use the explicit local AWS profile; ignore inherited AWS access-key variables.
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
export AWS_PROFILE="default"
export AWS_SHARED_CREDENTIALS_FILE="$CREDENTIALS_FILE"
export AWS_SDK_LOAD_CONFIG=1
export YC_TOKEN="$token"
unset token

backend_config="$(mktemp "${TMPDIR:-/tmp}/devops-diploma-foundation-backend.XXXXXX.hcl")"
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
key = "$foundation_state_key"
skip_region_validation = true
skip_credentials_validation = true
skip_requesting_account_id = true
skip_s3_checksum = true
BACKEND
chmod 600 "$backend_config"

# Keep init diagnostics off stdout so `output -raw > file` stays clean.
terraform -chdir="$FOUNDATION_DIR" init -input=false -backend-config="$backend_config" >&2

case "$COMMAND" in
  untaint)
    [[ $# -eq 1 ]] || fail "Для untaint укажи только один адрес ресурса."
    [[ "$1" == "yandex_storage_bucket.cluster_state" ]] || fail "Через wrapper разрешён untaint только cluster_state."
    terraform -chdir="$FOUNDATION_DIR" untaint "$1"
    ;;
  plan|plan-owner)
    terraform -chdir="$FOUNDATION_DIR" plan "$@"
    ;;
  apply|apply-owner)
    [[ $# -eq 1 ]] || fail "Для apply укажи ровно один абсолютный путь к сохранённому plan-файлу."
    [[ "$1" == /* ]] || fail "Для apply используй абсолютный путь к plan-файлу."
    [[ -f "$1" ]] || fail "Plan-файл не найден: $1"
    terraform -chdir="$FOUNDATION_DIR" apply "$1"
    ;;
  state)
    case "${1:-}" in
      list|show|pull)
        terraform -chdir="$FOUNDATION_DIR" state "$@"
        ;;
      *)
        fail "Разрешены state list, show, pull и адресный untaint cluster_state."
        ;;
    esac
    ;;
  *)
    terraform -chdir="$FOUNDATION_DIR" "$COMMAND" "$@"
    ;;
esac
