output "vpc_id" {
  description = "Site VPC ID."
  value       = module.network.vpc_id

}

output "public_subnet_ids" {
  description = "public subnet IDs in zone order."
  value       = module.network.public_subnet_ids

}

output "application_subnet_ids" {
  description = "application subnet IDs in zone order."
  value       = module.network.application_subnet_ids

}

output "security_group_ids" {
  description = "Group IDs keyed by alb, ec2, rds and efs."
  value       = module.security.security_group_ids

}

output "instance_profile_name" {
  description = "Launch template IAM profile."
  value       = module.security.instance_profile_name

}

output "database_endpoint" {
  description = "MySQL hostname and port."
  value       = module.database.database_endpoint

}

output "database_name" {
  description = "WordPress schema."
  value       = module.database.database_name

}

output "application_secret_arn" {
  description = "Application login secret identifier."
  value       = module.database.application_secret_arn

}

output "efs_id" {
  description = "Regional filesystem ID."
  value       = module.storage.efs_id

}

output "access_point_id" {
  description = "Content access point ID."
  value       = module.storage.access_point_id

}

output "cloudfront_domain" {
  description = "Canonical CloudFront hostname."
  value       = module.cdn.domain
}
output "alb_dns_name" {
  description = "DNS record target for the HTTPS origin."
  value       = module.compute.alb_dns_name
}
output "asg_name" {
  description = "Application group name, null during staging."
  value       = module.compute.asg_name
}

output "origin_hostname" {
  description = "Create this DNS record pointing at alb_dns_name."
  value       = var.origin_hostname
}
