variable "project_name" {
  type        = string
  description = "Name of the project"
  default     = "winter-arc"
}

variable "environment" {
  type        = string
  description = "Deployment environment"
  default     = "development"

  validation {
    condition = contains(
      ["development", "practice", "qa", "preprod", "production"],
      var.environment
    )
    error_message = "Environment must be development, practice, qa, preprod, or production."
  }
}

variable "message" {
  type        = string
  description = "Content of the generated file"
  default     = "Terraform Day 52 lab"
}

