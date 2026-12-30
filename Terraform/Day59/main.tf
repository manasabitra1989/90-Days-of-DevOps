terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

resource "local_file" "report" {
  filename        = "${path.module}/day59.txt"
  content         = "Terraform CI pipeline validation."
  file_permission = "0644"
}
