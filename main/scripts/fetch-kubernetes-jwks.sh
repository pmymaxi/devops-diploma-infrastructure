#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

# Получает JWKS непосредственно из Kubernetes API после установки кластера.
# Файл записывается в main/.generated и используется Terraform для активации WIF.

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
MAIN_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
GENERATED_DIR="$MAIN_DIR/.generated"
OUTPUT_FILE="$GENERATED_DIR/cluster-jwks.json"
KUBECONFIG_FILE="${KUBECONFIG:-$HOME/.kube/devops-diploma-selfhosted.yaml}"
TFVARS_FILE="$MAIN_DIR/main.auto.tfvars.json"

log() {
  printf '[INFO] %s\n' "$*"
}

fail() {
  printf '[ERROR] %s\n' "$*" >&2
  exit 1
}

for cmd in kubectl jq; do
  command -v "$cmd" >/dev/null 2>&1 || fail "Не найдена обязательная команда: $cmd"
done

[[ -r "$KUBECONFIG_FILE" ]] || fail "Не найден или недоступен kubeconfig: $KUBECONFIG_FILE"
[[ -r "$TFVARS_FILE" ]] || fail "Не найден файл Main Terraform: $TFVARS_FILE"

EXPECTED_ISSUER="$(jq -er '.foundation.kubernetes_oidc_issuer' "$TFVARS_FILE")" \
  || fail "В main.auto.tfvars.json не задан foundation.kubernetes_oidc_issuer."
[[ -n "$EXPECTED_ISSUER" ]] || fail "Ожидаемый Kubernetes OIDC issuer пустой."

mkdir -p "$GENERATED_DIR"
chmod 700 "$GENERATED_DIR"
TEMP_FILE="$(mktemp "$GENERATED_DIR/.cluster-jwks.json.XXXXXX")"
trap 'rm -f -- "$TEMP_FILE"' EXIT

log "Проверка доступности Kubernetes API..."
kubectl --kubeconfig "$KUBECONFIG_FILE" get nodes --request-timeout=15s >/dev/null \
  || fail "Kubernetes API недоступен через указанный kubeconfig."

log "Получение OIDC discovery configuration..."
DISCOVERY="$(kubectl --kubeconfig "$KUBECONFIG_FILE" get --raw '/.well-known/openid-configuration' --request-timeout=15s)" \
  || fail "Не удалось получить OIDC discovery configuration."
ACTUAL_ISSUER="$(jq -er '.issuer' <<< "$DISCOVERY")" \
  || fail "В OIDC discovery отсутствует поле issuer."

[[ "$ACTUAL_ISSUER" == "$EXPECTED_ISSUER" ]] || fail \
  "Issuer Kubernetes не совпадает с Terraform: ожидался '$EXPECTED_ISSUER', получен '$ACTUAL_ISSUER'."

log "Получение JWKS из Kubernetes API..."
kubectl --kubeconfig "$KUBECONFIG_FILE" get --raw '/openid/v1/jwks' --request-timeout=15s > "$TEMP_FILE" \
  || fail "Не удалось получить JWKS через /openid/v1/jwks."

jq -e '
  type == "object" and
  (.keys | type == "array") and
  (.keys | length > 0) and
  all(.keys[]; type == "object" and has("kty") and has("kid"))
' "$TEMP_FILE" >/dev/null \
  || fail "Kubernetes API вернул некорректный JWKS или список ключей пуст."

KEY_COUNT="$(jq -r '.keys | length' "$TEMP_FILE")"
chmod 600 "$TEMP_FILE"
mv -f -- "$TEMP_FILE" "$OUTPUT_FILE"
trap - EXIT

log "JWKS успешно сохранён: $OUTPUT_FILE"
log "Issuer проверен: $ACTUAL_ISSUER"
log "Количество публичных ключей: $KEY_COUNT"
log "Содержимое ключей не выводилось в терминал."
