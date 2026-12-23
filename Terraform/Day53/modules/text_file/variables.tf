variable "filename" {
  type = string
}

variable "content" {
  type = string
}

variable "environment" {
  type        = string
  description = "Deployment environment"

  validation {
    condition = contains(
      ["development", "preprod", "production"],
      var.environment
    )
    error_message = "Invalid deployment environment."
  }
}
