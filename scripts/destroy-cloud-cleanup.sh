#!/usr/bin/env bash
set -Eeuo pipefail

fail() {
  echo "ОШИБКА: $*" >&2
  exit 1
}

# Получить атрибут ресурса непосредственно из Terraform State.
state_attribute() {
  local state_json="$1"
  local module="$2"
  local resource_type="$3"
  local resource_name="$4"
  local attribute="$5"

  jq -er \
    --arg module "$module" \
    --arg type "$resource_type" \
    --arg name "$resource_name" \
    --arg attribute "$attribute" \
    '.resources[]
     | select(.module == $module and .type == $type and .name == $name)
     | .instances[0].attributes[$attribute]
     | select(. != null and . != "")' \
    <<< "$state_json"
}

validate_id() {
  local label="$1"
  local value="$2"

  [[ "$value" =~ ^[a-z][-_0-9a-zA-Z.]{0,49}$ ]] \
    || fail "Некорректный $label: $value"
}

binding_exists() {
  local folder_id="$1"
  local role="$2"
  local sa_id="$3"
  local bindings

  bindings="$(yc resource-manager folder list-access-bindings \
    "$folder_id" --format json)" \
    || fail "не удалось прочитать IAM-привязки папки $folder_id."

  jq -e --arg role "$role" --arg sa "$sa_id" \
    'any(.[]; .role_id == $role and .subject.id == $sa
      and .subject.type == "serviceAccount")' \
    <<< "$bindings" >/dev/null
}

ensure_binding() {
  local folder_id="$1"
  local role="$2"
  local sa_id="$3"

  if binding_exists "$folder_id" "$role" "$sa_id"; then
    echo "IAM: роль $role уже назначена."
  else
    echo "IAM: назначаю роль $role..."
    yc resource-manager folder add-access-binding "$folder_id" \
      --role "$role" \
      --service-account-id "$sa_id"

    binding_exists "$folder_id" "$role" "$sa_id" \
      || fail "не удалось назначить роль $role."
  fi
}

remove_binding_if_exists() {
  local folder_id="$1"
  local role="$2"
  local sa_id="$3"

  if binding_exists "$folder_id" "$role" "$sa_id"; then
    echo "IAM: удаляю временную роль $role..."
    yc resource-manager folder remove-access-binding "$folder_id" \
      --role "$role" \
      --service-account-id "$sa_id"
  else
    echo "IAM: роль $role уже отсутствует."
  fi

  if binding_exists "$folder_id" "$role" "$sa_id"; then
    fail "временная роль $role осталась назначенной."
  fi

  echo "IAM: отсутствие временной роли $role подтверждено."
  return 0
}

if [[ "${CONFIRM_DESTROY:-}" != "destroy-devops-diploma" ]]; then
  echo "ОТКАЗ: Cloud cleanup требует CONFIRM_DESTROY=destroy-devops-diploma." >&2
  exit 2
fi

case "${1:-}" in
  prepare)
    [[ $# -eq 3 ]] || fail "prepare MAIN_RUNNER BOOTSTRAP_RUNNER"

    MAIN_RUNNER="$2"
    BOOTSTRAP_RUNNER="$3"

    yc iam whoami >/dev/null

    echo "Получаю идентификаторы из Terraform Main State..."
    MAIN_STATE_JSON="$("$MAIN_RUNNER" state pull)" \
      || fail "не удалось прочитать Main State."

    PROJECT_FOLDER_ID="$("$MAIN_RUNNER" output -raw folder_id)"
    WIF_ENABLED_STATE="$("$MAIN_RUNNER" output -raw jenkins_wif_enabled)"

    [[ "$WIF_ENABLED_STATE" == true || "$WIF_ENABLED_STATE" == false ]] \
      || fail "Не удалось определить состояние Jenkins WIF."

    if [[ "$WIF_ENABLED_STATE" == true ]]; then
      WIF_FEDERATION_FOLDER_ID="$(state_attribute \
        "$MAIN_STATE_JSON" module.foundation \
        yandex_iam_workload_identity_oidc_federation \
        jenkins_kubernetes folder_id)"

      [[ "$WIF_FEDERATION_FOLDER_ID" == "$PROJECT_FOLDER_ID" ]] \
        || fail "Folder ID федерации WIF не совпадает с Project Folder ID."
    fi

    IDENTITY_FOLDER_ID="$(state_attribute \
      "$MAIN_STATE_JSON" module.jenkins_identity \
      yandex_iam_service_account jenkins folder_id)"

    REGISTRY_ID="$(state_attribute \
      "$MAIN_STATE_JSON" module.foundation \
      yandex_container_registry diploma id)"

    TF_SA_ID="$("$BOOTSTRAP_RUNNER" output -raw terraform_service_account_id)"

    validate_id "Project Folder ID" "$PROJECT_FOLDER_ID"
    validate_id "Jenkins Identity Folder ID" "$IDENTITY_FOLDER_ID"
    validate_id "Container Registry ID" "$REGISTRY_ID"
    validate_id "Terraform Service Account ID" "$TF_SA_ID"

    echo "Project Folder: $PROJECT_FOLDER_ID"
    echo "Jenkins Identity Folder: $IDENTITY_FOLDER_ID"
    echo "Container Registry: $REGISTRY_ID"
    echo "Terraform Service Account: $TF_SA_ID"

    echo
    echo "========== ВОССТАНОВЛЕНИЕ IAM =========="

    ensure_binding "$IDENTITY_FOLDER_ID" \
      "resource-manager.admin" "$TF_SA_ID"

    ensure_binding "$IDENTITY_FOLDER_ID" \
      "iam.serviceAccounts.admin" "$TF_SA_ID"

    if [[ "$WIF_ENABLED_STATE" == true ]]; then
      ensure_binding "$PROJECT_FOLDER_ID" \
        "iam.workloadIdentityFederations.editor" "$TF_SA_ID"
    else
      echo "IAM: WIF выключен, роль federation editor не требуется."
    fi

    echo
    echo "========== ОЧИСТКА CONTAINER REGISTRY =========="

    repositories_json="$(yc container repository list \
      --registry-id "$REGISTRY_ID" --format json)"

    jq -e 'type == "array"' <<< "$repositories_json" >/dev/null \
      || fail "неожиданный формат списка репозиториев."

    mapfile -t repositories < <(
      jq -r '.[].name // empty' <<< "$repositories_json"
    )

    for repository in "${repositories[@]}"; do
      echo "Репозиторий: $repository"

      images_json="$(yc container image list \
        --registry-id "$REGISTRY_ID" \
        --repository-name "$repository" \
        --format json)"

      jq -e 'type == "array"' <<< "$images_json" >/dev/null \
        || fail "неожиданный формат списка образов."

      mapfile -t image_ids < <(
        jq -r '.[].id // empty' <<< "$images_json"
      )

      if ((${#image_ids[@]} > 0)); then
        echo "Удаляю образов: ${#image_ids[@]}"
        yc container image delete "${image_ids[@]}"
      else
        echo "Образы отсутствуют."
      fi

      images_json="$(yc container image list \
        --registry-id "$REGISTRY_ID" \
        --repository-name "$repository" \
        --format json)"

      jq -e 'length == 0' <<< "$images_json" >/dev/null \
        || fail "в репозитории остались образы: $repository"
    done

    echo "IAM и Container Registry подготовлены."
    ;;

  resume-jenkins-sa)
    [[ $# -eq 3 ]] || fail "resume-jenkins-sa MAIN_RUNNER BOOTSTRAP_RUNNER"

    MAIN_RUNNER="$2"
    BOOTSTRAP_RUNNER="$3"

    echo "Получаю остаточный Terraform State..."
    MAIN_STATE_JSON="$("$MAIN_RUNNER" state pull)" \
      || fail "не удалось прочитать Main State."

    jq -e '
      any(.resources[];
        .module == "module.jenkins_identity"
        and .type == "yandex_iam_service_account"
        and .name == "jenkins")
    ' <<< "$MAIN_STATE_JSON" >/dev/null \
      || fail "В Main State не найден Jenkins Service Account."

    IDENTITY_FOLDER_ID="$(state_attribute \
      "$MAIN_STATE_JSON" module.jenkins_identity \
      yandex_iam_service_account jenkins folder_id)"

    JENKINS_SA_ID="$(state_attribute \
      "$MAIN_STATE_JSON" module.jenkins_identity \
      yandex_iam_service_account jenkins id)"

    TF_SA_ID="$("$BOOTSTRAP_RUNNER" output -raw terraform_service_account_id)"

    validate_id "Jenkins Identity Folder ID" "$IDENTITY_FOLDER_ID"
    validate_id "Jenkins Service Account ID" "$JENKINS_SA_ID"
    validate_id "Terraform Service Account ID" "$TF_SA_ID"

    echo "Jenkins Identity Folder: $IDENTITY_FOLDER_ID"
    echo "Jenkins Service Account: $JENKINS_SA_ID"
    echo "Terraform Service Account: $TF_SA_ID"

    echo
    echo "========== ПРОВЕРКА ПРАВ =========="

    ensure_binding "$IDENTITY_FOLDER_ID" \
      "resource-manager.admin" "$TF_SA_ID"

    ensure_binding "$IDENTITY_FOLDER_ID" \
      "iam.serviceAccounts.admin" "$TF_SA_ID"

    echo "Необходимые IAM-права проверены."
    ;;

  finalize)
    [[ $# -eq 3 ]] || fail "finalize FOLDER_ID TF_SA_ID"

    validate_id "Project Folder ID" "$2"
    validate_id "Terraform Service Account ID" "$3"

    remove_binding_if_exists "$2" \
      "iam.workloadIdentityFederations.editor" "$3"

    echo "Временные IAM-права очищены."
    ;;

  *)
    fail "prepare MAIN_RUNNER BOOTSTRAP_RUNNER | finalize FOLDER_ID TF_SA_ID"
    ;;
esac
