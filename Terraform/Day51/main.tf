terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

variable "project_name" {
  type        = string
  description = "Name of the Terraform project"
  default     = "winter-arc-day51"
}

resource "local_file" "demo" {
  filename        = "${path.module}/hello.txt"
  content         = "Hello from Terraform: ${var.project_name}"
  file_permission = "0644"
}

output "created_file_path" {
  value = local_file.demo.filename
}
