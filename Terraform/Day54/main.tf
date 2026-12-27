terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

resource "local_file" "demo" {
  filename        = "${path.module}/report.txt"
  content         = "Billing application state management lab."
  file_permission = "0644"
}
