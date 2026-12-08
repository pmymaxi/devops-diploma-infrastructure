module "jenkins_identity" {
  source = "./modules/jenkins-identity"

  cloud_id                     = var.cloud_id
  project_folder_id            = var.folder_id
  terraform_service_account_id = var.terraform_service_account_id

  identity_folder_name        = var.jenkins_identity.identity_folder_name
  identity_folder_description = var.jenkins_identity.identity_folder_description
  service_account_name        = var.jenkins_identity.service_account_name
  service_account_description = var.jenkins_identity.service_account_description
  labels                      = var.jenkins_identity.labels
}

module "foundation" {
  source = "./modules/foundation"

  cloud_id     = var.cloud_id
  folder_id    = var.folder_id
  destroy_mode = var.destroy_mode
  default_zone = var.foundation.default_zone

  resource_prefix = var.foundation.resource_prefix
  vpc_cidr        = var.foundation.vpc_cidr
  subnets         = var.foundation.subnets
  nat_subnet      = var.foundation.nat_subnet

  nat_admin_cidrs         = var.foundation.nat_admin_cidrs
  nat_ssh_public_key_path = var.foundation.nat_ssh_public_key_path
  nat_instance            = var.foundation.nat_instance

  ycr_puller = var.foundation.ycr_puller
  csi_driver = var.foundation.csi_driver

  object_storage_endpoint    = var.foundation.object_storage_endpoint
  jenkins_service_account_id = module.jenkins_identity.service_account_id
  main_state_bucket_name     = var.foundation.main_state_bucket_name

  kubernetes_oidc_issuer                  = var.foundation.kubernetes_oidc_issuer
  kubernetes_oidc_audience                = var.foundation.kubernetes_oidc_audience
  kubernetes_jenkins_namespace            = var.foundation.kubernetes_jenkins_namespace
  kubernetes_jenkins_service_account_name = var.foundation.kubernetes_jenkins_service_account_name
  kubernetes_jwks_object_key              = var.foundation.kubernetes_jwks_object_key
  enable_jenkins_wif                      = var.enable_jenkins_wif
}

module "cluster" {
  source = "./modules/cluster"

  resource_prefix = var.cluster.resource_prefix

  admin_cidrs         = var.admin_cidrs
  public_ipv4_cidr    = var.cluster.public_ipv4_cidr
  ssh_public_key_path = var.ssh_public_key_path
  ssh_user            = var.cluster.ssh_user

  ubuntu_image_id     = var.cluster.ubuntu_image_id
  compute_platform_id = var.cluster.compute_platform_id
  boot_disk_type      = var.cluster.boot_disk_type
  nodes               = var.cluster.nodes

  tcp_protocol = var.cluster.tcp_protocol
  any_protocol = var.cluster.any_protocol

  ssh_port         = var.cluster.ssh_port
  k8s_api_port     = var.cluster.k8s_api_port
  http_port        = var.cluster.http_port
  https_port       = var.cluster.https_port
  traefik_nodeport = var.cluster.traefik_nodeport

  foundation = {
    vpc_id     = module.foundation.vpc_id
    subnet_ids = module.foundation.subnet_ids

    k8s_internal_security_group_id = module.foundation.k8s_internal_security_group_id

    nat_instance_private_ip = module.foundation.nat_instance_private_ip
    nat_instance_public_ip  = module.foundation.nat_instance_public_ip
    nat_instance_ssh_user   = module.foundation.nat_instance_ssh_user

    vpc_cidr = module.foundation.vpc_cidr
  }
}
