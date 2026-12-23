output "file_path" {
  value = local_file.this.filename
}

output "file_checksum" {
  value       = local_file.this.content_sha256
  description = "SHA256 checksum of the generated file"
}
