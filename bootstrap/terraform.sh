#!/usr/bin/env bash
# Unified Terraform runner for the Yandex Cloud bootstrap root module.
# Bootstrap deliberately keeps its state local: it creates the remote state bucket.
set -Eeuo pipefail
umask 077

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
BOOTSTRAP_DIR="$SCRIPT_DIR"
PERSONAL_TFVARS="$BOOTSTRAP_DIR/personal.auto.tfvars"
PROJECT_TFVARS="$BOOTSTRAP_DIR/terraform.tfvars"

usage() {
  cat <<'USAGE'
Использование:
  ./terraform.sh plan [аргументы Terraform]
  ./terraform.sh apply /absolute/path/to/checked.tfplan
  ./terraform.sh validate
  ./terraform.sh output [аргументы Terraform]
  ./terraform.sh show [аргументы Terraform]
  ./terraform.sh state list|show|pull [аргументы Terraform]
  ./terraform.sh import ADDRESS IMPORT_ID
  ./terraform.sh providers
  ./terraform.sh fmt [аргументы Terraform]
  ./terraform.sh version

Примеры:
  ./terraform.sh validate
  ./terraform.sh plan -out=/tmp/bootstrap.tfplan
  ./terraform.sh show /tmp/bootstrap.tfplan
  ./terraform.sh apply /tmp/bootstrap.tfplan

Bootstrap использует локальный Terraform State и не настраивает S3 backend.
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
    exec terraform -chdir="$BOOTSTRAP_DIR" fmt "$@"
    ;;
  version)
    exec terraform version "$@"
    ;;
  destroy)
    fail "destroy заблокирован. Для удаления Bootstrap нужен отдельный осознанный процесс."
    ;;
  plan|apply|validate|output|show|state|providers|import)
    ;;
  *)
    usage
    fail "Неподдерживаемая команда Terraform: $COMMAND"
    ;;
esac

for cmd in yc terraform; do
  command -v "$cmd" >/dev/null 2>&1 || fail "Не найдена обязательная команда: $cmd"
done

[[ -r "$PERSONAL_TFVARS" ]] || fail "Не найден файл конфигурации: $PERSONAL_TFVARS"
[[ -r "$PROJECT_TFVARS" ]] || fail "Не найден файл конфигурации: $PROJECT_TFVARS"

# Do not let variables from previously sourced shell scripts override tfvars.
while IFS='=' read -r env_name _; do
  case "$env_name" in
    TF_VAR_*) unset "$env_name" ;;
  esac
done < <(env)

# Bootstrap is the root of trust for the remote state bucket.
# First run: use the active yc identity.
# Subsequent runs: impersonate the Terraform service account from local state.
service_account_id=""

if service_account_id="$(terraform -chdir="$BOOTSTRAP_DIR" output -raw terraform_service_account_id 2>/dev/null)" \
   && [[ -n "$service_account_id" ]]; then

  [[ "$service_account_id" =~ ^[a-z0-9]{20,}$ ]] \
    || fail "Некорректный terraform_service_account_id в Bootstrap state."

  token="$(yc iam create-token \
    --impersonate-service-account-id "$service_account_id")" \
    || fail "Не удалось получить IAM token через impersonation сервисного аккаунта Bootstrap."

  printf 'Authentication: service account impersonation\n' >&2
else
  token="$(yc iam create-token)" \
    || fail "Не удалось получить IAM token из активного профиля yc для первичной настройки Bootstrap."

  printf 'Authentication: active yc profile (initial Bootstrap setup)\n' >&2
fi

[[ -n "$token" ]] || fail "Yandex Cloud вернул пустой IAM token."

export YC_TOKEN="$token"
unset token

# Local state only: no S3 credentials, backend config or migration.
# Redirect init output to stderr so output -raw remains clean when redirected.
terraform -chdir="$BOOTSTRAP_DIR" init -input=false >&2

case "$COMMAND" in
  plan)
    terraform -chdir="$BOOTSTRAP_DIR" plan "$@"
    ;;
  apply)
    [[ $# -eq 1 ]] \
      || fail "Для apply укажи ровно один абсолютный путь к сохранённому plan-файлу."

    [[ "$1" == /* ]] \
      || fail "Для apply используй абсолютный путь к plan-файлу."

    [[ -f "$1" ]] \
      || fail "Plan-файл не найден: $1"

    terraform -chdir="$BOOTSTRAP_DIR" apply "$1"
    ;;
  import)
    [[ $# -eq 2 ]] \
      || fail "Для import укажи ADDRESS и IMPORT_ID."
    terraform -chdir="$BOOTSTRAP_DIR" import -input=false "$@"
    ;;
  state)
    case "${1:-}" in
      list|show|pull)
        terraform -chdir="$BOOTSTRAP_DIR" state "$@"
        ;;
      *)
        fail "Через wrapper разрешены только read-only команды state: list, show, pull."
        ;;
    esac
    ;;
  *)
    terraform -chdir="$BOOTSTRAP_DIR" "$COMMAND" "$@"
    ;;
esac
