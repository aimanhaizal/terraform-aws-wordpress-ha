output "vpc_id" {
  description = "Site VPC ID."
  value       = aws_vpc.site.id

}

output "public_subnet_ids" {
  description = "public subnet IDs in zone order."
  value       = [for i in range(2) : aws_subnet.tier["public-${i}"].id]

}

output "application_subnet_ids" {
  description = "application subnet IDs in zone order."
  value       = [for i in range(2) : aws_subnet.tier["application-${i}"].id]

}

output "database_subnet_ids" {
  description = "database subnet IDs in zone order."
  value       = [for i in range(2) : aws_subnet.tier["database-${i}"].id]

}
