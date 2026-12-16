output "efs_id" {
  description = "Regional filesystem ID."
  value       = aws_efs_file_system.content.id
  depends_on  = [aws_efs_mount_target.application, aws_efs_file_system_policy.transport]
}

output "access_point_id" {
  description = "Content access point ID."
  value       = aws_efs_access_point.content.id

}
