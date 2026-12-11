#!/usr/bin/env bash
set -Eeuo pipefail
set +x
umask 077

MODE="${1:-}"

[[ "$MODE" == "plan" || "$MODE" == "apply" ]] || {
  echo "Использование: $0 {plan|apply}" >&2
  exit 2
}

: "${YC_SERVICE_ACCOUNT_ID:?Не задан YC_SERVICE_ACCOUNT_ID}"
: "${YC_TERRAFORM_SERVICE_ACCOUNT_ID:?Не задан YC_TERRAFORM_SERVICE_ACCOUNT_ID}"
: "${YC_JENKINS_IDENTITY_FOLDER_ID:?Не задан YC_JENKINS_IDENTITY_FOLDER_ID}"
: "${YC_CLOUD_ID:?Не задан YC_CLOUD_ID}"
: "${YC_FOLDER_ID:?Не задан YC_FOLDER_ID}"
: "${YC_ZONE:?Не задан YC_ZONE}"
: "${YC_REGION:?Не задан YC_REGION}"
: "${YC_OIDC_AUDIENCE:?Не задан YC_OIDC_AUDIENCE}"
: "${YC_OBJECT_STORAGE_ENDPOINT:?Не задан YC_OBJECT_STORAGE_ENDPOINT}"
: "${MAIN_STATE_BUCKET:?Не задан MAIN_STATE_BUCKET}"
: "${MAIN_STATE_KEY:?Не задан MAIN_STATE_KEY}"

MAIN_DIR="${WORKSPACE:-$PWD}/main"
INPUT_DIR="/var/run/terraform-inputs"
TOKEN_FILE="/var/run/secrets/tokens/token"

GENERATED="$MAIN_DIR/.generated"
BACKEND_CONFIG="$(mktemp /tmp/jenkins-main-backend.XXXXXX.hcl)"
PLAN_FILE="$GENERATED/main.tfplan"
PLAN_JSON_FILE="$GENERATED/main.tfplan.json"

cleanup() {
  rm -f "$BACKEND_CONFIG" "$PLAN_JSON_FILE"
  unset JENKINS_IAM_TOKEN TERRAFORM_IAM_TOKEN
  unset JWT TOKEN_RESPONSE TERRAFORM_TOKEN_RESPONSE
  unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
  unset YC_TOKEN TF_VAR_terraform_service_account_id
  unset TF_VAR_jenkins_identity_folder_id
}
trap cleanup EXIT

fail() {
  echo "ERROR: $1" >&2
  exit 1
}

# Проверяем сохранённый Plan и блокируем любые удаления и замены ресурсов.
validate_saved_plan() {
  [[ -s "$PLAN_FILE" ]] || fail "Сохранённый Main Terraform plan не найден."

  terraform -chdir="$MAIN_DIR" show -json "$PLAN_FILE" > "$PLAN_JSON_FILE" \
    || fail "Не удалось получить JSON-представление Terraform Plan."

  chmod 600 "$PLAN_JSON_FILE"

  if jq -e \
    '[.resource_changes[]? | select((.change.actions // []) | index("delete"))] | length == 0' \
    "$PLAN_JSON_FILE" >/dev/null; then
    echo "Plan Guard: удалений и замен ресурсов не обнаружено."
    return 0
  fi

  echo "ОШИБКА: Plan содержит удаление или замену ресурсов:" >&2
  jq -r \
    '.resource_changes[]?
     | select((.change.actions // []) | index("delete"))
     | "  - \(.address): \(.change.actions | join(" -> "))"' \
    "$PLAN_JSON_FILE" >&2

  fail "Terraform Apply заблокирован Plan Guard."
}

echo "===== ПРОВЕРКА ВХОДНЫХ ПАРАМЕТРОВ ====="

[[ -d "$MAIN_DIR" ]] || fail "Не найден Terraform root: $MAIN_DIR"
[[ -r "$TOKEN_FILE" ]] || fail "Не найден проецируемый OIDC-токен Kubernetes."

[[ "$MAIN_STATE_BUCKET" =~ ^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$ ]] \
  || fail "Некорректное имя Main State bucket."

[[ "$MAIN_STATE_KEY" =~ ^[a-zA-Z0-9._/-]+$ ]] \
  || fail "Некорректный ключ Main State."

[[ "$YC_REGION" =~ ^[a-z0-9-]+$ ]] \
  || fail "Некорректный YC_REGION."

[[ "$YC_OBJECT_STORAGE_ENDPOINT" =~ ^https://[A-Za-z0-9.-]+(:[0-9]+)?$ ]] \
  || fail "Некорректный Object Storage endpoint."

[[ "$YC_JENKINS_IDENTITY_FOLDER_ID" =~ ^[a-z0-9]{20,}$ ]] \
  || fail "Некорректный YC_JENKINS_IDENTITY_FOLDER_ID."

mkdir -p "$GENERATED"
chmod 700 "$GENERATED"

echo
echo "===== ПОДГОТОВКА TERRAFORM INPUTS ====="

for file in \
  main.auto.tfvars.json \
  personal.auto.tfvars \
  ssh-public-key.pub \
  cluster-jwks.json
do
  [[ -r "$INPUT_DIR/$file" ]] || fail "Не найден Terraform input: $file"
done

cp "$INPUT_DIR/main.auto.tfvars.json" "$MAIN_DIR/main.auto.tfvars.json"

# Для NAT/Bastion и Kubernetes используется один публичный SSH-ключ.
# Подменяем локальный путь на файл, смонтированный в Jenkins workspace.
SSH_KEY_RELATIVE_PATH=".generated/ssh_public_key.pub"
TEMP_TFVARS="$MAIN_DIR/main.auto.tfvars.json.tmp"

jq --arg ssh_path "$SSH_KEY_RELATIVE_PATH" '
  if (.foundation | type) != "object" then
    error("В main.auto.tfvars.json отсутствует объект foundation")
  else
    .foundation.nat_ssh_public_key_path = $ssh_path
  end
' "$MAIN_DIR/main.auto.tfvars.json" > "$TEMP_TFVARS"

mv "$TEMP_TFVARS" "$MAIN_DIR/main.auto.tfvars.json"

jq -e --arg ssh_path "$SSH_KEY_RELATIVE_PATH" '
  .foundation.nat_ssh_public_key_path == $ssh_path
' "$MAIN_DIR/main.auto.tfvars.json" >/dev/null || {
  echo "Не удалось настроить путь к SSH-ключу NAT/Bastion." >&2
  exit 1
}
cp "$INPUT_DIR/personal.auto.tfvars" "$MAIN_DIR/personal.auto.tfvars"
cp "$INPUT_DIR/ssh-public-key.pub" "$GENERATED/ssh_public_key.pub"
cp "$INPUT_DIR/cluster-jwks.json" "$GENERATED/cluster-jwks.json"

chmod 600 \
  "$MAIN_DIR/main.auto.tfvars.json" \
  "$MAIN_DIR/personal.auto.tfvars" \
  "$GENERATED/ssh_public_key.pub" \
  "$GENERATED/cluster-jwks.json"

jq -e 'type == "object"' "$MAIN_DIR/main.auto.tfvars.json" >/dev/null \
  || fail "main.auto.tfvars.json содержит некорректный JSON."

jq -e '(.keys | type == "array") and (.keys | length > 0)' \
  "$GENERATED/cluster-jwks.json" >/dev/null \
  || fail "cluster-jwks.json не содержит корректный JWKS."

# Переопределяем локальный путь к открытому SSH-ключу для Jenkins workspace.
cat > "$MAIN_DIR/zz-jenkins.auto.tfvars" <<'TFVARS'
ssh_public_key_path = ".generated/ssh_public_key.pub"
TFVARS

chmod 600 "$MAIN_DIR/zz-jenkins.auto.tfvars"

echo "Terraform root: $MAIN_DIR"
echo "State bucket:   $MAIN_STATE_BUCKET"
echo "State key:      $MAIN_STATE_KEY"

echo
echo "===== ОБМЕН KUBERNETES JWT НА IAM TOKEN YANDEX CLOUD ====="

echo "===== 1. ОБМЕН KUBERNETES JWT НА IAM TOKEN JENKINS SA ====="

JWT="$(cat "$TOKEN_FILE")"

TOKEN_RESPONSE="$(
  curl -fsS --retry 2 \
    -X POST "https://auth.yandex.cloud/oauth/token" \
    -H "Content-Type: application/x-www-form-urlencoded" \
    --data-urlencode "grant_type=urn:ietf:params:oauth:grant-type:token-exchange" \
    --data-urlencode "requested_token_type=urn:ietf:params:oauth:token-type:access_token" \
    --data-urlencode "audience=$YC_SERVICE_ACCOUNT_ID" \
    --data-urlencode "subject_token=$JWT" \
    --data-urlencode "subject_token_type=urn:ietf:params:oauth:token-type:id_token"
)"

JENKINS_IAM_TOKEN="$(jq -er '.access_token' <<< "$TOKEN_RESPONSE")"

unset JWT TOKEN_RESPONSE

[[ -n "$JENKINS_IAM_TOKEN" ]] || fail "Не удалось получить IAM token Jenkins SA."

echo "IAM token Jenkins SA получен."

echo
echo "===== 2. ПОЛУЧЕНИЕ IAM TOKEN TERRAFORM SERVICE ACCOUNT ====="

TERRAFORM_TOKEN_RESPONSE="$(
  curl -fsS --retry 2 \
    -X POST "https://iam.api.cloud.yandex.net/iam/v1/tokens:createForServiceAccount" \
    -H "Authorization: Bearer $JENKINS_IAM_TOKEN" \
    -H "Content-Type: application/json" \
    --data "$(jq -cn \
      --arg service_account_id "$YC_TERRAFORM_SERVICE_ACCOUNT_ID" \
      '{serviceAccountId: $service_account_id}')"
)"

TERRAFORM_IAM_TOKEN="$(jq -er '.iamToken' <<< "$TERRAFORM_TOKEN_RESPONSE")"

unset JENKINS_IAM_TOKEN TERRAFORM_TOKEN_RESPONSE

[[ -n "$TERRAFORM_IAM_TOKEN" ]] \
  || fail "Не удалось получить IAM token Terraform Service Account."

echo "IAM token Terraform SA получен."

create_ephemeral_key() {
  local policy="$1"
  local session="$2"
  local payload

  payload="$(
    jq -cn \
      --arg subject "$YC_TERRAFORM_SERVICE_ACCOUNT_ID" \
      --arg session "$session" \
      --arg policy "$policy" \
      --arg duration "3600s" \
      '{
        subjectId: $subject,
        sessionName: $session,
        policy: $policy,
        duration: $duration
      }'
  )"

  curl -fsS --retry 2 \
    -X POST "https://iam.api.cloud.yandex.net/iam/aws-compatibility/v1/ephemeralAccessKeys" \
    -H "Authorization: Bearer $TERRAFORM_IAM_TOKEN" \
    -H "Content-Type: application/json" \
    --data "$payload"
}

export YC_TOKEN="$TERRAFORM_IAM_TOKEN"
export TF_VAR_terraform_service_account_id="$YC_TERRAFORM_SERVICE_ACCOUNT_ID"
export TF_VAR_jenkins_identity_folder_id="$YC_JENKINS_IDENTITY_FOLDER_ID"
export YC_CLOUD_ID YC_FOLDER_ID
export AWS_EC2_METADATA_DISABLED=true
export AWS_DEFAULT_REGION="$YC_REGION"
export AWS_MAX_ATTEMPTS=3

echo
echo "===== ПОЛИТИКА ДОСТУПА К MAIN TERRAFORM STATE ====="

STATE_POLICY="$(
  jq -cn \
    --arg bucket "arn:aws:s3:::$MAIN_STATE_BUCKET" \
    --arg state "arn:aws:s3:::$MAIN_STATE_BUCKET/$MAIN_STATE_KEY" \
    --arg lock "arn:aws:s3:::$MAIN_STATE_BUCKET/$MAIN_STATE_KEY.tflock" \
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
          Action: [
            "s3:GetObject",
            "s3:PutObject",
            "s3:DeleteObject"
          ],
          Resource: [$state, $lock]
        }
      ]
    }'
)"

STATE_KEY_RESPONSE="$(
  create_ephemeral_key "$STATE_POLICY" "jenkins-main-${BUILD_NUMBER:-0}"
)"

export AWS_ACCESS_KEY_ID="$(jq -er '.accessKeyId' <<< "$STATE_KEY_RESPONSE")"
export AWS_SECRET_ACCESS_KEY="$(jq -er '.secret' <<< "$STATE_KEY_RESPONSE")"
export AWS_SESSION_TOKEN="$(jq -er '.sessionToken' <<< "$STATE_KEY_RESPONSE")"

unset STATE_KEY_RESPONSE

[[ -n "$AWS_ACCESS_KEY_ID" && -n "$AWS_SECRET_ACCESS_KEY" && -n "$AWS_SESSION_TOKEN" ]] \
  || fail "Не удалось получить временные S3 credentials."

echo
echo "===== ПОДГОТОВКА MAIN S3 BACKEND ====="

cat > "$BACKEND_CONFIG" <<BACKEND
endpoints = {
  s3 = "$YC_OBJECT_STORAGE_ENDPOINT"
}
bucket = "$MAIN_STATE_BUCKET"
region = "$YC_REGION"
key = "$MAIN_STATE_KEY"
skip_region_validation = true
skip_credentials_validation = true
skip_requesting_account_id = true
skip_s3_checksum = true
use_lockfile = true
BACKEND

chmod 600 "$BACKEND_CONFIG"

terraform -chdir="$MAIN_DIR" init \
  -input=false \
  -reconfigure \
  -backend-config="$BACKEND_CONFIG"

echo
echo "===== TERRAFORM $MODE ====="

if [[ "$MODE" == "plan" ]]; then
  # Не допускаем использование устаревшего Plan, если новая генерация завершится ошибкой.
  rm -f "$PLAN_FILE" "$PLAN_JSON_FILE"

  terraform -chdir="$MAIN_DIR" plan \
    -input=false \
    -lock-timeout=5m \
    -out="$PLAN_FILE"

  validate_saved_plan

  echo
  echo "===== ПОЛНЫЙ ПЛАН TERRAFORM ====="

  terraform -chdir="$MAIN_DIR" show \
    -no-color \
    "$PLAN_FILE"

  echo
  echo "План сохранён: $PLAN_FILE"
  echo "===== ПЛАН TERRAFORM СФОРМИРОВАН УСПЕШНО ====="

else
  [[ -s "$PLAN_FILE" ]] || fail "Сохранённый Main Terraform plan не найден."

  # Повторная проверка непосредственно перед Apply.
  validate_saved_plan

  terraform -chdir="$MAIN_DIR" apply \
    -input=false \
    -lock-timeout=5m \
    "$PLAN_FILE"
fi

echo
echo "Операция Main Terraform завершена."
