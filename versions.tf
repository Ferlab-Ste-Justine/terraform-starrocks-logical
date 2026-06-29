terraform {
  required_providers {
    mysql = {
      source  = "petoju/mysql"
      version = "= 3.0.94"
    }
  }
  required_version = ">= 1.5.0"
}
