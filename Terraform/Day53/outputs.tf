output "generated_file" {
  value = module.report_file.file_path
}

output "health_file_path" {
  value = module.health_file.file_path
}

output "report_checksum" {
  value = module.report_file.file_checksum
}

output "health_checksum" {
  value = module.health_file.file_checksum
}
