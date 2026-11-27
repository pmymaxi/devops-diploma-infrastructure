terraform {
  required_version = "~> 1.12.0"

  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = "= 0.245.0"
    }
  }

  backend "s3" {}

}
provider "yandex" {
  zone = var.yc_zone
}
