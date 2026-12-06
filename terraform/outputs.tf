output "ec2_public_ip" {
  description = "Public IPv4 address of the ConceptPulse host"
  value       = aws_instance.conceptpulse_host.public_ip
}

output "s3_archive_bucket" {
  description = "S3 bucket name for PostgreSQL backups and Lambda alert archives"
  value       = aws_s3_bucket.conceptpulse_archives.id
}

output "app_url" {
  description = "Live ConceptPulse 3-Tier Web URL"
  value       = "http://${aws_instance.conceptpulse_host.public_ip}"
}

output "grafana_url" {
  description = "Live Grafana Observability URL"
  value       = "http://${aws_instance.conceptpulse_host.public_ip}:3000"
}

output "prometheus_url" {
  description = "Live Prometheus Metrics URL"
  value       = "http://${aws_instance.conceptpulse_host.public_ip}:9090"
}

output "ssh_command" {
  description = "SSH connection command"
  value       = "ssh -i ${var.key_name}.pem ubuntu@${aws_instance.conceptpulse_host.public_ip}"
}