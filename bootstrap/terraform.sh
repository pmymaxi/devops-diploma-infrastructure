#!/usr/bin/env bash
# Unified Terraform runner for the Yandex Cloud bootstrap root module.
# Bootstrap deliberately keeps its state local: it creates the remote state bucket.
set -Eeuo pipefail
umask 077

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
BOOTSTRAP_DIR="$SCRIPT_DIR"
PERSONAL_TFVARS="$BOOTSTRAP_DIR/personal.auto.tfvars"
PROJECT_TFVARS="$BOOTSTRAP_DIR/terraform.tfvars"
GENERATED_DIR="$BOOTSTRAP_DIR/.generated"
DESTROY_PLAN_FILE="$GENERATED_DIR/bootstrap-destroy.tfplan"

usage() {
  cat <<'USAGE'
Использование:
  ./terraform.sh plan [аргументы Terraform]
  ./terraform.sh apply /absolute/path/to/checked.tfplan
  ./terraform.sh destroy-plan
  ./terraform.sh destroy-apply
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
Обычный apply отклоняет планы с удалением ресурсов.
Полное удаление доступно только через destroy-plan и destroy-apply.
USAGE
}

fail() {
  printf 'ERROR: %s\n' "$1" >&2
  exit 1
}


validate_plan_file() {
  local plan_file="$1"
  local plan_kind="$2"
  local json_file

  json_file="$(mktemp "${TMPDIR:-/tmp}/devops-bootstrap-plan.XXXXXX.json")" \
    || fail "Не удалось создать временный JSON-файл."

  if ! terraform -chdir="$BOOTSTRAP_DIR" show -json "$plan_file" > "$json_file"; then
    rm -f -- "$json_file"
    fail "Не удалось прочитать Terraform plan в JSON."
  fi

  case "$plan_kind" in
    normal)
      if ! jq -e '
        ([.resource_changes[]? |
          select(
            .mode == "managed" and
            (.change.actions | index("delete")) != null
          )] | length) == 0
      ' "$json_file" >/dev/null; then
        rm -f -- "$json_file"
        fail "Обычный Bootstrap apply запрещён: план содержит удаление ресурсов."
      fi
      ;;
    destroy)
      if ! jq -e '
        ([.resource_changes[]? |
          select(
            .mode == "managed" and
            .change.actions == ["delete"]
          )] | length) > 0
        and
        ([.resource_changes[]? |
          select(
            .mode == "managed" and
            .change.actions != ["delete"] and
            .change.actions != ["no-op"]
          )] | length) == 0
      ' "$json_file" >/dev/null; then
        rm -f -- "$json_file"
        fail "Bootstrap destroy plan отклонён: присутствуют посторонние действия."
      fi
      ;;
    *)
      rm -f -- "$json_file"
      fail "Неизвестный тип Terraform plan."
      ;;
  esac

  rm -f -- "$json_file"
  printf 'Проверка Bootstrap plan (%s) пройдена.\n' "$plan_kind" >&2
}

[[ $# -ge 1 ]] || { usage; exit 2; }
COMMAND="$1"
shift

if [[ "$COMMAND" == "destroy-apply" && "${CONFIRM_DESTROY:-}" != "destroy-devops-diploma" ]]; then
  echo "ОТКАЗ: Bootstrap Destroy требует CONFIRM_DESTROY=destroy-devops-diploma." >&2
  exit 2
fi

case "$COMMAND" in
  help|-h|--help)
    usage
    exit 0
    ;;
  fmt)
    exec terraform -chdir="$BOOTSTRAP_DIR" fmt "$@"
    ;;
  version)
    exec terraform version "$@"
    ;;
  destroy)
    fail "Используй отдельные команды destroy-plan и destroy-apply."
    ;;
  plan|apply|destroy-plan|destroy-apply|validate|output|show|state|providers|import)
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

# Удаление Bootstrap всегда выполняется оператором: Terraform SA и его права удаляются.
# Для обычных операций доступен явный выбор авторизации:
#   auto            — Terraform SA при наличии Bootstrap State, иначе активный оператор;
#   operator        — активный профиль yc (создание каталога и выдача IAM-прав);
#   service-account — принудительная impersonation Terraform SA.
if [[ "$COMMAND" == destroy-* ]]; then
  BOOTSTRAP_AUTH_MODE="operator"
else
  BOOTSTRAP_AUTH_MODE="${BOOTSTRAP_AUTH:-auto}"
fi

case "$BOOTSTRAP_AUTH_MODE" in
  operator)
    token="$(yc iam create-token)" \
      || fail "Не удалось получить IAM token активного профиля yc."
    printf 'Authentication: active yc profile (operator mode)\n' >&2
    ;;

  auto|service-account)
    # Читаем outputs в JSON: при пустом State команда output -raw
    # может вернуть предупреждение в stdout с успешным кодом завершения.
    outputs_json="{}"

    if outputs_json="$(terraform -chdir="$BOOTSTRAP_DIR" output -json 2>/dev/null)"; then
      jq -e 'type == "object"' <<<"$outputs_json" >/dev/null \
        || fail "Terraform output -json вернул некорректный JSON."
    else
      outputs_json="{}"
    fi

    if jq -e 'has("terraform_service_account_id")' <<<"$outputs_json" >/dev/null; then
      service_account_id="$(jq -er '
        .terraform_service_account_id.value
        | select(type == "string" and length > 0)
      ' <<<"$outputs_json")" \
        || fail "Некорректный terraform_service_account_id в Bootstrap outputs."

      [[ "$service_account_id" =~ ^[a-z0-9]{20,}$ ]] \
        || fail "Некорректный terraform_service_account_id в Bootstrap state."

      token="$(yc iam create-token \
        --impersonate-service-account-id "$service_account_id")" \
        || fail "Не удалось получить IAM token через impersonation сервисного аккаунта Bootstrap."

      printf 'Authentication: service account impersonation\n' >&2
    else
      [[ "$BOOTSTRAP_AUTH_MODE" != "service-account" ]] \
        || fail "Bootstrap State не содержит Terraform Service Account для impersonation."

      token="$(yc iam create-token)" \
        || fail "Не удалось получить IAM token из активного профиля yc."
      printf 'Authentication: active yc profile (initial Bootstrap setup)\n' >&2
    fi
    ;;

  *)
    fail "Неизвестный BOOTSTRAP_AUTH='$BOOTSTRAP_AUTH_MODE'. Допустимо: auto, operator, service-account."
    ;;
esac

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

    validate_plan_file "$1" normal

    terraform -chdir="$BOOTSTRAP_DIR" apply "$1"
    ;;
  destroy-plan)
    [[ $# -eq 0 ]] || fail "destroy-plan не принимает дополнительные аргументы."

    mkdir -p "$GENERATED_DIR"
    chmod 700 "$GENERATED_DIR"
    rm -f -- "$DESTROY_PLAN_FILE"

    printf '%s\n' 'Создание специального плана удаления Bootstrap...' >&2

    if ! terraform -chdir="$BOOTSTRAP_DIR" plan \
      -destroy \
      -var="destroy_mode=true" \
      -input=false \
      -out="$DESTROY_PLAN_FILE"; then
      rm -f -- "$DESTROY_PLAN_FILE"
      fail "Не удалось построить Bootstrap destroy plan."
    fi

    validate_plan_file "$DESTROY_PLAN_FILE" destroy

    printf '\n%s\n' '===== ПЛАН УДАЛЕНИЯ BOOTSTRAP =====' >&2
    terraform -chdir="$BOOTSTRAP_DIR" show -no-color "$DESTROY_PLAN_FILE"

    printf '\nПлан удаления сохранён: %s\n' "$DESTROY_PLAN_FILE" >&2
    ;;

  destroy-apply)
    [[ $# -eq 0 ]] || fail "destroy-apply не принимает дополнительные аргументы."
    [[ -s "$DESTROY_PLAN_FILE" ]] \
      || fail "Destroy plan не найден. Сначала выполни destroy-plan."

    validate_plan_file "$DESTROY_PLAN_FILE" destroy

    printf '%s\n' 'Применение проверенного плана удаления Bootstrap...' >&2

    APPLY_RC=0
    if terraform -chdir="$BOOTSTRAP_DIR" apply \
      -input=false \
      "$DESTROY_PLAN_FILE"; then
      APPLY_RC=0
    else
      APPLY_RC=$?
    fi

    rm -f -- "$DESTROY_PLAN_FILE"
    [[ "$APPLY_RC" -eq 0 ]] || exit "$APPLY_RC"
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
