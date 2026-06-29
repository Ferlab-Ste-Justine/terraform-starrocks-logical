provider "mysql" {
  endpoint = "${var.endpoint.host}:${var.endpoint.port}"
  username = var.root_credentials.username
  password = var.root_credentials.password

  custom_tls {
    config_key = "starrocks"
    ca_cert    = var.endpoint.ca_cert
  }
}
