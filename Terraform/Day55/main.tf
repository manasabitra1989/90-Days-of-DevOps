terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

resource "local_file" "environment" {
  filename = "${path.module}/${terraform.workspace}.txt"
  content  = "This file belongs to ${terraform.workspace}.\n${var.environment_message}\n"
}
