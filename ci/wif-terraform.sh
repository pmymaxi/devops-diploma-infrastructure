#!/usr/bin/env bash
set -Eeuo pipefail
set +x
umask 077

MODE="${1:-}"
[[ "$MODE" == "plan" || "$MODE" == "apply" ]] || {
  echo "Использование: $0 {plan|apply}" >&2
  exit 2
}

: "${YC_SERVICE_ACCOUNT_ID:?Missing WIF Service Account ID}"
: "${YC_CLOUD_ID:?Missing YC_CLOUD_ID}"
: "${YC_FOLDER_ID:?Missing YC_FOLDER_ID}"
: "${YC_ZONE:?Missing YC_ZONE}"
: "${YC_REGION:?Missing YC_REGION}"
: "${YC_OIDC_AUDIENCE:?Missing OIDC audience}"
: "${YC_OBJECT_STORAGE_ENDPOINT:?Missing Object Storage endpoint}"
: "${CLUSTER_STATE_BUCKET:?Missing Cluster State bucket}"
: "${CLUSTER_STATE_KEY:?Missing Cluster State key}"
: "${FOUNDATION_CONTRACT_BUCKET:?Missing Foundation Contract bucket}"
: "${FOUNDATION_CONTRACT_KEY:?Missing Foundation Contract key}"

CLUSTER_DIR="${WORKSPACE:-$PWD}/bootstrap/cluster"
INPUT_DIR="/var/run/terraform-inputs"
TOKEN_FILE="/var/run/secrets/tokens/token"
GENERATED="$CLUSTER_DIR/.generated"
BACKEND_CONFIG="$(mktemp /tmp/jenkins-cluster-backend.XXXXXX.hcl)"
CONTRACT_FILE="$GENERATED/foundation-contract.json"
PLAN_FILE="$GENERATED/cluster.tfplan"

cleanup() {
  rm -f "$BACKEND_CONFIG"
  unset IAM_TOKEN JWT TOKEN_RESPONSE AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
}
trap cleanup EXIT

[[ -r "$TOKEN_FILE" ]] || {
  echo "Не найден проецируемый OIDC-токен Kubernetes." >&2
  exit 1
}

mkdir -p "$GENERATED"
chmod 700 "$GENERATED"

if [[ "$MODE" == "plan" ]]; then
  for file in nodes.auto.tfvars.json project.auto.tfvars.json personal.auto.tfvars; do
    [[ -r "$INPUT_DIR/$file" ]] || {
      echo "Не найден подключённый входной файл Terraform: $file" >&2
      exit 1
    }
    cp "$INPUT_DIR/$file" "$CLUSTER_DIR/$file"
    chmod 600 "$CLUSTER_DIR/$file"
  done

  [[ -s "$INPUT_DIR/ssh-public-key.pub" ]] || {
    echo "Файл публичного SSH-ключа пуст." >&2
    exit 1
  }

  cp "$INPUT_DIR/ssh-public-key.pub" "$GENERATED/ssh_public_key.pub"
  chmod 600 "$GENERATED/ssh_public_key.pub"

  # Переопределяем локальный путь к SSH-ключу из personal.auto.tfvars.
  cat > "$CLUSTER_DIR/zz-jenkins.auto.tfvars" <<'TFVARS'
ssh_public_key_path = ".generated/ssh_public_key.pub"
TFVARS
  chmod 600 "$CLUSTER_DIR/zz-jenkins.auto.tfvars"
fi

# Обмениваем проецируемый JWT Kubernetes на краткосрочный IAM-токен Yandex Cloud.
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

IAM_TOKEN="$(jq -er '.access_token' <<< "$TOKEN_RESPONSE")"
unset JWT TOKEN_RESPONSE

create_ephemeral_key() {
  local policy="$1"
  local session="$2"
  local payload

  payload="$(
    jq -cn \
      --arg subject "$YC_SERVICE_ACCOUNT_ID" \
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
    -H "Authorization: Bearer $IAM_TOKEN" \
    -H "Content-Type: application/json" \
    --data "$payload"
}

export YC_TOKEN="$IAM_TOKEN"
export YC_CLOUD_ID YC_FOLDER_ID
export AWS_EC2_METADATA_DISABLED=true
export AWS_DEFAULT_REGION="$YC_REGION"
export AWS_MAX_ATTEMPTS=3

# Читаем закрытый контракт Foundation с временным ключом, разрешающим только GetObject.
if [[ "$MODE" == "plan" ]]; then
  CONTRACT_POLICY="$(
    jq -cn \
      --arg resource "arn:aws:s3:::$FOUNDATION_CONTRACT_BUCKET/$FOUNDATION_CONTRACT_KEY" \
      '{
        Version: "2012-10-17",
        Statement: [{
          Effect: "Allow",
          Principal: "*",
          Action: ["s3:GetObject"],
          Resource: $resource
        }]
      }'
  )"

  CONTRACT_KEY_RESPONSE="$(
    create_ephemeral_key "$CONTRACT_POLICY" "jenkins-contract-${BUILD_NUMBER:-0}"
  )"

  export AWS_ACCESS_KEY_ID="$(jq -er '.accessKeyId' <<< "$CONTRACT_KEY_RESPONSE")"
  export AWS_SECRET_ACCESS_KEY="$(jq -er '.secret' <<< "$CONTRACT_KEY_RESPONSE")"
  export AWS_SESSION_TOKEN="$(jq -er '.sessionToken' <<< "$CONTRACT_KEY_RESPONSE")"
  unset CONTRACT_KEY_RESPONSE

  aws s3api get-object \
    --no-cli-pager \
    --bucket "$FOUNDATION_CONTRACT_BUCKET" \
    --key "$FOUNDATION_CONTRACT_KEY" \
    --endpoint-url "$YC_OBJECT_STORAGE_ENDPOINT" \
    --region "$YC_REGION" \
    "$CONTRACT_FILE" >/dev/null

  unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN

  jq -e '
    (.keys == null) and
    (keys | sort) == [
      "k8s_internal_security_group_id",
      "nat_instance_private_ip",
      "nat_instance_public_ip",
      "nat_instance_ssh_user",
      "subnet_ids",
      "vpc_cidr",
      "vpc_id"
    ]
  ' "$CONTRACT_FILE" >/dev/null

  export TF_VAR_foundation_contract_json
  TF_VAR_foundation_contract_json="$(cat "$CONTRACT_FILE")"
fi

# Отдельная временная сессия с доступом только к бакету Cluster State и блокировке состояния.
STATE_POLICY="$(
  jq -cn \
    --arg bucket "arn:aws:s3:::$CLUSTER_STATE_BUCKET" \
    --arg state "arn:aws:s3:::$CLUSTER_STATE_BUCKET/$CLUSTER_STATE_KEY" \
    --arg lock "arn:aws:s3:::$CLUSTER_STATE_BUCKET/$CLUSTER_STATE_KEY.tflock" \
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
    }'
)"

STATE_KEY_RESPONSE="$(
  create_ephemeral_key "$STATE_POLICY" "jenkins-state-${BUILD_NUMBER:-0}"
)"

export AWS_ACCESS_KEY_ID="$(jq -er '.accessKeyId' <<< "$STATE_KEY_RESPONSE")"
export AWS_SECRET_ACCESS_KEY="$(jq -er '.secret' <<< "$STATE_KEY_RESPONSE")"
export AWS_SESSION_TOKEN="$(jq -er '.sessionToken' <<< "$STATE_KEY_RESPONSE")"
unset STATE_KEY_RESPONSE

cat > "$BACKEND_CONFIG" <<BACKEND
endpoints = {
  s3 = "$YC_OBJECT_STORAGE_ENDPOINT"
}
bucket = "$CLUSTER_STATE_BUCKET"
region = "$YC_REGION"
key = "$CLUSTER_STATE_KEY"
skip_region_validation = true
skip_credentials_validation = true
skip_requesting_account_id = true
skip_s3_checksum = true
use_lockfile = true
BACKEND
chmod 600 "$BACKEND_CONFIG"

terraform -chdir="$CLUSTER_DIR" init \
  -input=false \
  -reconfigure \
  -backend-config="$BACKEND_CONFIG"

if [[ "$MODE" == "plan" ]]; then
  terraform -chdir="$CLUSTER_DIR" plan \
    -input=false \
    -lock-timeout=5m \
    -out="$PLAN_FILE" \
    -var="yc_zone=$YC_ZONE" \
    -var="object_storage_bucket=$CLUSTER_STATE_BUCKET" \
    -var="object_storage_region=$YC_REGION"

  echo "===== СВОДКА ПЛАНА TERRAFORM ====="
  terraform -chdir="$CLUSTER_DIR" show -no-color "$PLAN_FILE" |
    grep -E '^(Plan:|No changes)' || true
  echo "План сохранён во временной рабочей области Jenkins."
else
  [[ -s "$PLAN_FILE" ]] || {
    echo "Сохранённый план Terraform не найден." >&2
    exit 1
  }

  terraform -chdir="$CLUSTER_DIR" apply \
    -input=false \
    -lock-timeout=5m \
    "$PLAN_FILE"
fi
