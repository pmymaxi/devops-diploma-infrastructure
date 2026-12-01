#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
BOOTSTRAP_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"

fail() {
    printf 'ОШИБКА: %s\n' "$1" >&2
    exit 1
}

[[ $# -ge 1 ]] || fail "Использование: ./terraform.sh {fmt|version|validate|plan|show|output|state|providers|apply}"

COMMAND="$1"
shift

case "$COMMAND" in
    fmt)
        exec terraform -chdir="$SCRIPT_DIR" fmt "$@"
        ;;
    version)
        exec terraform version "$@"
        ;;
    apply)
        [[ $# -eq 1 ]] || fail "Для apply укажи ровно один сохранённый файл плана."
        [[ "$1" == /* && -f "$1" ]] || fail "Для apply требуется существующий файл плана с абсолютным путём."
        ;;
    destroy)
        fail "Команда destroy заблокирована этой обёрткой."
        ;;
    validate|plan|show|output|state|providers)
        ;;
    *)
        fail "Неподдерживаемая команда Terraform: $COMMAND"
        ;;
esac

for cmd in terraform yc jq; do
    command -v "$cmd" >/dev/null 2>&1 || fail "Required command not found: $cmd"
done

terraform -chdir="$SCRIPT_DIR" init -input=false >&2

case "$COMMAND" in
    plan|apply)
        [[ -f "$BOOTSTRAP_DIR/terraform.tfstate" ]] ||
            fail "Bootstrap local state not found."

        [[ -r "$BOOTSTRAP_DIR/terraform.tfvars" ]] ||
            fail "Bootstrap terraform.tfvars not found."

        cloud_id="$(
            printf 'var.cloud_id\n' |
                terraform -chdir="$BOOTSTRAP_DIR" console -no-color |
                jq -er '.'
        )" || fail "Could not resolve cloud_id from Bootstrap."

        terraform_sa_id="$(
            terraform -chdir="$BOOTSTRAP_DIR" output -raw terraform_service_account_id
        )" || fail "Could not read Terraform service account ID from Bootstrap state."

        project_folder_id="$(
            printf 'var.folder_id\n' |
                terraform -chdir="$BOOTSTRAP_DIR" console -no-color |
                jq -er '.'
        )" || fail "Could not resolve project folder ID from Bootstrap."

        kubernetes_jwks_bucket_name="$(
            "$BOOTSTRAP_DIR/foundation/terraform.sh" output -raw kubernetes_jwks_bucket_name
        )" || fail "Не удалось получить имя JWKS-бакета из Foundation."

        [[ -n "$cloud_id" && -n "$terraform_sa_id" && -n "$project_folder_id" && -n "$kubernetes_jwks_bucket_name" ]] ||
            fail "Bootstrap или Foundation outputs не содержат обязательных значений."

        # Аутентификация от имени текущей учётной записи владельца облака.
        # Здесь не используется impersonation существующего сервисного аккаунта Terraform.
        unset YC_TOKEN TF_VAR_cloud_id TF_VAR_project_folder_id TF_VAR_terraform_service_account_id TF_VAR_kubernetes_jwks_bucket_name

        export YC_TOKEN
        YC_TOKEN="$(yc iam create-token)" ||
            fail "Could not obtain IAM token from the active yc profile."

        export TF_VAR_cloud_id="$cloud_id"
        export TF_VAR_project_folder_id="$project_folder_id"
        export TF_VAR_terraform_service_account_id="$terraform_sa_id"
        export TF_VAR_kubernetes_jwks_bucket_name="$kubernetes_jwks_bucket_name"

        if [[ "$COMMAND" == "plan" ]]; then
            terraform -chdir="$SCRIPT_DIR" plan "$@"
        else
            terraform -chdir="$SCRIPT_DIR" apply "$1"
        fi
        ;;
    validate)
        terraform -chdir="$SCRIPT_DIR" validate "$@"
        ;;
    show)
        terraform -chdir="$SCRIPT_DIR" show "$@"
        ;;
    output)
        terraform -chdir="$SCRIPT_DIR" output "$@"
        ;;
    state)
        case "${1:-}" in
            list|show)
                terraform -chdir="$SCRIPT_DIR" state "$@"
                ;;
            *)
                fail "Для state разрешены только команды чтения list и show."
                ;;
        esac
        ;;
    providers)
        terraform -chdir="$SCRIPT_DIR" providers "$@"
        ;;
esac
