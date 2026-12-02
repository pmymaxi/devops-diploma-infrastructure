# Ресурсы передаются под управление единого Main Terraform root.
# destroy = false гарантирует, что Terraform не удалит объекты Yandex Cloud.

removed {
  from = yandex_resourcemanager_folder.jenkins_identity

  lifecycle {
    destroy = false
  }
}

removed {
  from = yandex_iam_service_account.jenkins

  lifecycle {
    destroy = false
  }
}

removed {
  from = yandex_iam_service_account_iam_member.jenkins_federated_credential_viewer

  lifecycle {
    destroy = false
  }
}

removed {
  from = yandex_iam_service_account_iam_member.terraform_federated_credential_editor

  lifecycle {
    destroy = false
  }
}

removed {
  from = yandex_resourcemanager_folder_iam_member.jenkins_compute_editor

  lifecycle {
    destroy = false
  }
}

removed {
  from = yandex_resourcemanager_folder_iam_member.jenkins_container_registry_viewer

  lifecycle {
    destroy = false
  }
}

removed {
  from = yandex_resourcemanager_folder_iam_member.jenkins_ephemeral_key_admin

  lifecycle {
    destroy = false
  }
}

removed {
  from = yandex_resourcemanager_folder_iam_member.jenkins_iam_viewer

  lifecycle {
    destroy = false
  }
}

removed {
  from = yandex_resourcemanager_folder_iam_member.jenkins_lockbox_viewer

  lifecycle {
    destroy = false
  }
}

removed {
  from = yandex_resourcemanager_folder_iam_member.jenkins_resource_manager_auditor

  lifecycle {
    destroy = false
  }
}

removed {
  from = yandex_resourcemanager_folder_iam_member.jenkins_storage_viewer

  lifecycle {
    destroy = false
  }
}

removed {
  from = yandex_resourcemanager_folder_iam_member.jenkins_vpc_security_groups_admin

  lifecycle {
    destroy = false
  }
}

removed {
  from = yandex_resourcemanager_folder_iam_member.terraform_wif_federation_editor

  lifecycle {
    destroy = false
  }
}

removed {
  from = yandex_resourcemanager_folder_iam_member.terraform_wif_federation_user

  lifecycle {
    destroy = false
  }
}

removed {
  from = yandex_storage_bucket_iam_binding.jenkins_kubernetes_jwks_reader

  lifecycle {
    destroy = false
  }
}
