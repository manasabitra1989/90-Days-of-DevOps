output "created_file_path" {
  value       = local_file.demo.filename
  description = "Path of the generated file"
}

output "project_environment" {
  value       = "${var.project_name} / ${var.environment}"
  description = "Project name and deployment environment"
}


output "reference_file_content" {
  value       = data.local_file.reference.content
  description = "Content retrieved from an existing file"
}

output "reference_file_id" {
  value       = data.local_file.reference.id
  description = "Identifier of the existing file"
}
