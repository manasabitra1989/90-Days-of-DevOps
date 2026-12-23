terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

module "report_file" {
  source      = "./modules/text_file"
  filename    = "${path.module}/report.txt"
  content     = "Billing application deployment report - Version 2."
  environment = "preprod"
}

module "health_file" {
  source      = "./modules/text_file"
  filename    = "${path.module}/health.txt"
  content     = "Billing application health check - All services operational."
  environment = "production"
}
