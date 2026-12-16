output "security_group_ids" {
  description = "Group IDs keyed by alb, ec2, rds and efs."
  value       = { for k, g in aws_security_group.tier : k => g.id }

}

output "role_name" {
  description = "Application policy attachment target."
  value       = aws_iam_role.application.name

}

output "role_arn" {
  description = "EFS client principal."
  value       = aws_iam_role.application.arn

}

output "instance_profile_name" {
  description = "Launch template IAM profile."
  value       = aws_iam_instance_profile.application.name

}
