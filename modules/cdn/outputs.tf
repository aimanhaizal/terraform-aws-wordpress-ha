output "domain" {
  description = "Canonical CloudFront hostname."
  value       = aws_cloudfront_distribution.site.domain_name
}
