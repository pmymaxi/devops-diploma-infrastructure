#!/usr/bin/env bash
# Локальный runner Terraform Main для ручного запуска и оркестратора.
set -Eeuo pipefail
set +x
umask 077

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
MAIN_DIR="$SCRIPT_DIR"
INFRA_DIR="$(cd -- "$MAIN_DIR/.." && pwd -P)"
BOOTSTRAP_RUNNER="$INFRA_DIR/bootstrap/terraform.sh"
BACKEND_FILE="$MAIN_DIR/backend.hcl"
GENERATED_DIR="$MAIN_DIR/.generated"
PLAN_FILE="$GENERATED_DIR/local-main.tfplan"
DESTROY_PLAN_FILE="$GENERATED_DIR/local-main-destroy.tfplan"
BACKEND_CONFIG=""

cleanup() {
  local exit_code=$?
  [[ -z "$BACKEND_CONFIG" ]] || rm -f -- "$BACKEND_CONFIG"
  unset YC_TOKEN TF_VAR_terraform_service_account_id TF_VAR_jenkins_identity_folder_id
  unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
  unset OPERATOR_IAM_TOKEN TERRAFORM_IAM_TOKEN TF_SA_ID
  unset STATE_POLICY STATE_KEY_RESPONSE PAYLOAD
  exit "$exit_code"
}
trap cleanup EXIT

fail() {
  printf 'ERROR: %s\n' "$1" >&2
  exit 1
}


# Проверка сохранённого Terraform plan перед применением.
validate_plan_file() {
  local plan_file="$1"
  local plan_kind="$2"
  local json_file

  json_file="$(mktemp "${TMPDIR:-/tmp}/devops-main-plan.XXXXXX.json")" \
    || fail "Не удалось создать временный JSON-файл для проверки plan."

  if ! terraform -chdir="$MAIN_DIR" show -json "$plan_file" > "$json_file"; then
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
        fail "Обычный apply заблокирован: план содержит удаление ресурсов."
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
        fail "Destroy plan отклонён: обнаружены действия, отличные от удаления."
      fi
      ;;
    *)
      rm -f -- "$json_file"
      fail "Неизвестный тип Terraform plan: $plan_kind"
      ;;
  esac

  rm -f -- "$json_file"
  printf 'Проверка plan (%s) пройдена.\n' "$plan_kind" >&2
}

usage() {
  cat <<'USAGE'
Использование:
  ./terraform.sh validate
  ./terraform.sh fmt [аргументы Terraform]
  ./terraform.sh version
  ./terraform.sh plan [аргументы Terraform plan]
  ./terraform.sh apply /absolute/path/to/saved.tfplan
  ./terraform.sh destroy-plan
  ./terraform.sh destroy-apply
  ./terraform.sh output [аргументы Terraform output]
  ./terraform.sh show [аргументы Terraform show]
  ./terraform.sh state list|show|pull [аргументы Terraform state]
  ./terraform.sh providers

Особенности:
  - Bootstrap State остаётся локальным.
  - Main State использует существующий main/backend.hcl.
  - Для Main создаются временные S3 credentials с доступом только к Main State.
  - Блокировка S3 lock-файлом включается независимо от содержимого backend.hcl.
  - plan сохраняется в main/.generated/local-main.tfplan.
  - apply принимает только ранее сохранённый plan по абсолютному пути.
  - destroy доступен только через отдельные destroy-plan и destroy-apply.
  - обычный apply запрещает планы с удалением ресурсов.
USAGE
}

[[ $# -ge 1 ]] || { usage; exit 2; }
MODE="$1"
shift

if [[ "$MODE" == "destroy-apply" && "${CONFIRM_DESTROY:-}" != "destroy-devops-diploma" ]]; then
  echo "ОТКАЗ: Main Destroy требует CONFIRM_DESTROY=destroy-devops-diploma." >&2
  exit 2
fi

case "$MODE" in
  help|-h|--help)
    usage
    exit 0
    ;;
  version)
    exec terraform version "$@"
    ;;
  fmt)
    exec terraform -chdir="$MAIN_DIR" fmt "$@"
    ;;
  validate)
    command -v terraform >/dev/null 2>&1 || fail "Не найдена команда terraform."

    # Изолируем validate от сохранённой конфигурации S3 backend.
    VALIDATE_DATA_DIR="$(mktemp -d "${TMPDIR:-/tmp}/devops-main-validate.XXXXXX")" \
      || fail "Не удалось создать временный каталог Terraform validate."

    chmod 700 "$VALIDATE_DATA_DIR"

    VALIDATE_RC=0

    if TF_DATA_DIR="$VALIDATE_DATA_DIR" terraform -chdir="$MAIN_DIR" init \
      -backend=false -input=false; then

      if TF_DATA_DIR="$VALIDATE_DATA_DIR" terraform -chdir="$MAIN_DIR" validate "$@"; then
        VALIDATE_RC=0
      else
        VALIDATE_RC=$?
      fi
    else
      VALIDATE_RC=$?
    fi

    # Удаляем только временные данные локальной проверки.
    rm -rf -- "$VALIDATE_DATA_DIR"

    exit "$VALIDATE_RC"
    ;;
  destroy)
    fail "destroy заблокирован. Используй отдельный проверенный сценарий удаления инфраструктуры."
    ;;
  plan|apply|destroy-plan|destroy-apply|output|show|state|providers)
    ;;
  *)
    usage
    fail "Неподдерживаемая команда: $MODE"
    ;;
esac

for cmd in yc terraform jq curl; do
  command -v "$cmd" >/dev/null 2>&1 || fail "Не найдена обязательная команда: $cmd"
done

[[ -x "$BOOTSTRAP_RUNNER" ]] || fail "Не найден исполняемый Bootstrap runner: $BOOTSTRAP_RUNNER"
[[ -r "$BACKEND_FILE" ]] || fail "Не найден Main backend config: $BACKEND_FILE"

read_backend_value() {
  local key="$1"
  local value

  value="$(awk -v wanted="$key" '
    $1 == wanted && $2 == "=" {
      value = $3
      gsub(/"/, "", value)
      print value
      exit
    }
  ' "$BACKEND_FILE")"

  printf '%s' "$value"
}

STATE_BUCKET="$(read_backend_value bucket)"
STATE_REGION="$(read_backend_value region)"
STATE_KEY="$(read_backend_value key)"
OBJECT_STORAGE_ENDPOINT="$(awk '
  $1 == "s3" && $2 == "=" {
    value = $3
    gsub(/"/, "", value)
    print value
    exit
  }
' "$BACKEND_FILE")"

[[ "$STATE_BUCKET" =~ ^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$ ]] \
  || fail "В backend.hcl отсутствует или некорректен bucket."
[[ "$STATE_REGION" =~ ^[a-z0-9-]+$ ]] \
  || fail "В backend.hcl отсутствует или некорректен region."
[[ "$STATE_KEY" =~ ^[a-zA-Z0-9._/-]+$ ]] \
  || fail "В backend.hcl отсутствует или некорректен key."
[[ "$OBJECT_STORAGE_ENDPOINT" =~ ^https://[A-Za-z0-9.-]+(:[0-9]+)?$ ]] \
  || fail "В backend.hcl отсутствует или некорректен Object Storage endpoint."

mkdir -p "$GENERATED_DIR"
chmod 700 "$GENERATED_DIR"

printf '%s\n' '===== ПОЛУЧЕНИЕ ПАРАМЕТРОВ BOOTSTRAP =====' >&2
TF_SA_ID="$("$BOOTSTRAP_RUNNER" output -raw terraform_service_account_id)" \
  || fail "Не удалось получить terraform_service_account_id из Bootstrap State."
BOOTSTRAP_BUCKET="$("$BOOTSTRAP_RUNNER" output -raw state_bucket_name)" \
  || fail "Не удалось получить state_bucket_name из Bootstrap State."
JENKINS_IDENTITY_FOLDER_ID="$("$BOOTSTRAP_RUNNER" output -raw jenkins_identity_folder_id)" \
  || fail "Не удалось получить jenkins_identity_folder_id из Bootstrap State. Сначала примени Bootstrap."

[[ "$TF_SA_ID" =~ ^[a-z0-9]{20,}$ ]] \
  || fail "Bootstrap вернул некорректный Terraform Service Account ID."
[[ "$JENKINS_IDENTITY_FOLDER_ID" =~ ^[a-z0-9]{20,}$ ]] \
  || fail "Bootstrap вернул некорректный Jenkins Identity Folder ID."
[[ "$BOOTSTRAP_BUCKET" == "$STATE_BUCKET" ]] \
  || fail "Bucket в Main backend.hcl не совпадает с state_bucket_name из Bootstrap State."

printf '%s\n' 'Terraform Service Account: получен.' >&2
printf '%s\n' 'Main State bucket: совпадает с Bootstrap.' >&2

printf '\n%s\n' '===== ПОЛУЧЕНИЕ IAM TOKEN =====' >&2
# Отдельный токен оператора используется для создания временных ключей backend.
# Право iam.serviceAccounts.accessKeyAdmin назначается оператору через Bootstrap.
OPERATOR_IAM_TOKEN="$(yc iam create-token)" \
  || fail "Не удалось получить IAM token активного профиля yc."
[[ -n "$OPERATOR_IAM_TOKEN" ]] || fail "Активный профиль yc вернул пустой IAM token."

# Terraform Provider работает от имени Terraform Service Account.
TERRAFORM_IAM_TOKEN="$(yc iam create-token --impersonate-service-account-id "$TF_SA_ID")" \
  || fail "Не удалось получить IAM token через impersonation Terraform Service Account."
[[ -n "$TERRAFORM_IAM_TOKEN" ]] || fail "Не получен IAM token Terraform Service Account."

export YC_TOKEN="$TERRAFORM_IAM_TOKEN"
export TF_VAR_terraform_service_account_id="$TF_SA_ID"
export TF_VAR_jenkins_identity_folder_id="$JENKINS_IDENTITY_FOLDER_ID"
export AWS_EC2_METADATA_DISABLED=true
export AWS_DEFAULT_REGION="$STATE_REGION"
export AWS_MAX_ATTEMPTS=3

printf '%s\n' 'IAM tokens получены.' >&2

printf '\n%s\n' '===== СОЗДАНИЕ ВРЕМЕННЫХ S3 CREDENTIALS =====' >&2
STATE_POLICY="$(jq -cn \
  --arg bucket "arn:aws:s3:::$STATE_BUCKET" \
  --arg state "arn:aws:s3:::$STATE_BUCKET/$STATE_KEY" \
  --arg lock "arn:aws:s3:::$STATE_BUCKET/$STATE_KEY.tflock" \
  '{
    Version: "2012-10-17",
    Statement: [
      {
        Effect: "Allow",
        Principal: "*",
        Action: ["s3:ListBucket"],
        Resource: $bucket
      },
      {
        Effect: "Allow",
        Principal: "*",
        Action: ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
        Resource: [$state, $lock]
      }
    ]
  }')"

PAYLOAD="$(jq -cn \
  --arg subject "$TF_SA_ID" \
  --arg session "local-main-$(date -u +%Y%m%dT%H%M%SZ)" \
  --arg policy "$STATE_POLICY" \
  '{
    subjectId: $subject,
    sessionName: $session,
    policy: $policy,
    duration: "3600s"
  }')"

STATE_KEY_RESPONSE="$(curl -fsS --retry 2 \
  -X POST 'https://iam.api.cloud.yandex.net/iam/aws-compatibility/v1/ephemeralAccessKeys' \
  -H "Authorization: Bearer $OPERATOR_IAM_TOKEN" \
  -H 'Content-Type: application/json' \
  --data "$PAYLOAD")" \
  || fail "Не удалось создать временные S3 credentials. Проверь право оператора iam.serviceAccounts.accessKeyAdmin для Terraform Service Account."

export AWS_ACCESS_KEY_ID="$(jq -er '.accessKeyId' <<< "$STATE_KEY_RESPONSE")" \
  || fail "В ответе Yandex Cloud отсутствует accessKeyId."
export AWS_SECRET_ACCESS_KEY="$(jq -er '.secret' <<< "$STATE_KEY_RESPONSE")" \
  || fail "В ответе Yandex Cloud отсутствует secret."
export AWS_SESSION_TOKEN="$(jq -er '.sessionToken' <<< "$STATE_KEY_RESPONSE")" \
  || fail "В ответе Yandex Cloud отсутствует sessionToken."

[[ -n "$AWS_ACCESS_KEY_ID" && -n "$AWS_SECRET_ACCESS_KEY" && -n "$AWS_SESSION_TOKEN" ]] \
  || fail "Yandex Cloud вернул неполные временные S3 credentials."

unset OPERATOR_IAM_TOKEN TERRAFORM_IAM_TOKEN STATE_POLICY PAYLOAD STATE_KEY_RESPONSE
printf '%s\n' 'Временные S3 credentials получены (срок действия — 1 час).' >&2

printf '\n%s\n' '===== ПОДГОТОВКА S3 BACKEND С БЛОКИРОВКОЙ =====' >&2
BACKEND_CONFIG="$(mktemp /tmp/devops-main-backend.XXXXXX.hcl)" \
  || fail "Не удалось создать временный backend config."

# Используем локальный backend.hcl, но принудительно включаем единый S3 lock-файл.
awk '
  /^[[:space:]]*use_lockfile[[:space:]]*=/ {
    print "use_lockfile = true"
    found = 1
    next
  }
  { print }
  END {
    if (!found) print "use_lockfile = true"
  }
' "$BACKEND_FILE" > "$BACKEND_CONFIG"
chmod 600 "$BACKEND_CONFIG"

# Диагностический вывод init направляем в stderr, чтобы output -json/-raw
# оставался пригодным для передачи в Ansible и другие автоматизированные задачи.
terraform -chdir="$MAIN_DIR" init \
  -input=false \
  -reconfigure \
  -backend-config="$BACKEND_CONFIG" >&2

if [[ "$MODE" == "output" ]]; then
  terraform -chdir="$MAIN_DIR" output "$@"
  exit $?
fi

printf '\n%s\n' "===== TERRAFORM MAIN: $MODE =====" >&2

case "$MODE" in
  plan)
    for arg in "$@"; do
      [[ "$arg" != -out && "$arg" != -out=* ]] \
        || fail "Путь plan задаётся runner автоматически: $PLAN_FILE"
      [[ "$arg" != -lock=false ]] \
        || fail "Отключать блокировку Terraform State запрещено. Используется S3 lock-файл."
    done

    PLAN_RC=0
    if terraform -chdir="$MAIN_DIR" plan \
      -input=false \
      -lock-timeout=5m \
      -out="$PLAN_FILE" \
      "$@"; then
      PLAN_RC=0
    else
      PLAN_RC=$?
    fi

    # Код 2 означает, что plan успешно построен и содержит изменения.
    # Его необходимо вернуть вызывающему скрипту, но сначала показать plan.
    [[ "$PLAN_RC" -eq 0 || "$PLAN_RC" -eq 2 ]] \
      || exit "$PLAN_RC"

    validate_plan_file "$PLAN_FILE" normal

    printf '\n%s\n' '===== ПОЛНЫЙ TERRAFORM PLAN =====' >&2
    terraform -chdir="$MAIN_DIR" show -no-color "$PLAN_FILE"
    printf '\nПлан сохранён: %s\n' "$PLAN_FILE" >&2
    exit "$PLAN_RC"
    ;;
  apply)
    [[ $# -eq 1 ]] || fail "Для apply укажи ровно один абсолютный путь к сохранённому plan-файлу."
    [[ "$1" == /* ]] || fail "Для apply используй абсолютный путь к plan-файлу."
    [[ -s "$1" ]] || fail "Plan-файл не найден или пуст: $1"

    validate_plan_file "$1" normal

    terraform -chdir="$MAIN_DIR" apply \
      -input=false \
      -lock-timeout=5m \
      "$1"
    ;;
  destroy-plan)
    [[ $# -eq 0 ]] || fail "destroy-plan не принимает дополнительные аргументы."

    rm -f -- "$DESTROY_PLAN_FILE"

    printf '%s\n' 'Создание специального плана удаления Main...' >&2

    if ! terraform -chdir="$MAIN_DIR" plan \
      -destroy \
      -var="destroy_mode=true" \
      -input=false \
      -lock-timeout=5m \
      -out="$DESTROY_PLAN_FILE"; then
      rm -f -- "$DESTROY_PLAN_FILE"
      fail "Не удалось построить destroy plan."
    fi

    validate_plan_file "$DESTROY_PLAN_FILE" destroy

    printf '\n%s\n' '===== ПЛАН УДАЛЕНИЯ MAIN =====' >&2
    terraform -chdir="$MAIN_DIR" show -no-color "$DESTROY_PLAN_FILE"

    printf '\nПлан удаления сохранён: %s\n' "$DESTROY_PLAN_FILE" >&2
    ;;

  destroy-apply)
    [[ $# -eq 0 ]] || fail "destroy-apply не принимает дополнительные аргументы."
    [[ -s "$DESTROY_PLAN_FILE" ]] \
      || fail "Destroy plan не найден. Сначала выполни destroy-plan."

    validate_plan_file "$DESTROY_PLAN_FILE" destroy

    printf '%s\n' 'Применение проверенного плана удаления Main...' >&2

    APPLY_RC=0
    if terraform -chdir="$MAIN_DIR" apply \
      -input=false \
      -lock-timeout=5m \
      "$DESTROY_PLAN_FILE"; then
      APPLY_RC=0
    else
      APPLY_RC=$?
    fi

    rm -f -- "$DESTROY_PLAN_FILE"

    [[ "$APPLY_RC" -eq 0 ]] || exit "$APPLY_RC"
    ;;

  output)
    terraform -chdir="$MAIN_DIR" output "$@"
    ;;
  show)
    terraform -chdir="$MAIN_DIR" show "$@"
    ;;
  state)
    case "${1:-}" in
      list|show|pull)
        terraform -chdir="$MAIN_DIR" state "$@"
        ;;
      *)
        fail "Разрешены только read-only команды state: list, show, pull."
        ;;
    esac
    ;;
  providers)
    terraform -chdir="$MAIN_DIR" providers "$@"
    ;;
esac

printf '\n%s\n' 'Операция Terraform Main завершена.' >&2
