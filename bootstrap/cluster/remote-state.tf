data "terraform_remote_state" "foundation" {
  backend = "s3"

  config = {
    endpoints = {
      s3 = var.object_storage_endpoint
    }

    bucket = var.object_storage_bucket
    key    = var.foundation_state_key
    region = var.object_storage_region

    skip_region_validation      = true
    skip_credentials_validation = true
    skip_requesting_account_id  = true
    skip_s3_checksum            = true
  }
}