output "alb_dns_name" {
  description = "DNS record target for the HTTPS origin."
  value       = aws_lb.site.dns_name
}
output "asg_name" {
  description = "Application group name, null during staging."
  value       = one(aws_autoscaling_group.site[*].name)
}
