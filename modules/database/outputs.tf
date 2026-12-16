output "database_endpoint" {
  description = "MySQL hostname and port."
  value       = aws_db_instance.wordpress.endpoint

}

output "database_name" {
  description = "WordPress schema."
  value       = aws_db_instance.wordpress.db_name

}

output "application_secret_arn" {
  description = "Application login secret identifier."
  value       = aws_secretsmanager_secret.application.arn
  depends_on  = [aws_secretsmanager_secret_version.application]
}
