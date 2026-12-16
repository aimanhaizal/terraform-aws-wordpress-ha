locals {
  origin_id   = "school-alb"
  disabled    = "4135ea2d-6df8-44a3-9df3-4b5a84be39ad"
  except_host = "b689b0a8-53d0-40ab-baf2-68738e2966ac"
  optimized   = "658327ea-f89d-4fab-a63d-7e88639e58f6"
}
resource "aws_cloudfront_distribution" "site" {
  enabled         = true
  is_ipv6_enabled = true
  comment         = "School WordPress"
  origin {
    domain_name = var.origin_hostname
    origin_id   = local.origin_id
    custom_header {
      name  = "X-School-Origin"
      value = var.origin_token
    }
    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }
  default_cache_behavior {
    target_origin_id         = local.origin_id
    allowed_methods          = ["GET", "HEAD", "OPTIONS", "POST", "PUT", "PATCH", "DELETE"]
    cached_methods           = ["GET", "HEAD"]
    viewer_protocol_policy   = "redirect-to-https"
    cache_policy_id          = local.disabled
    origin_request_policy_id = local.except_host
    compress                 = true
  }
  dynamic "ordered_cache_behavior" {
    for_each = ["wp-includes/css/dashicons.min.css", "wp-includes/js/jquery/jquery.min.js"]
    content {
      path_pattern           = ordered_cache_behavior.value
      target_origin_id       = local.origin_id
      allowed_methods        = ["GET", "HEAD"]
      cached_methods         = ["GET", "HEAD"]
      cache_policy_id        = local.optimized
      viewer_protocol_policy = "redirect-to-https"
      compress               = true
    }
  }
  dynamic "custom_error_response" {
    for_each = [400, 403, 404, 405, 414, 416, 500, 501, 502, 503, 504]
    content {
      error_code            = custom_error_response.value
      error_caching_min_ttl = 0
    }
  }
  restrictions {
    geo_restriction { restriction_type = "none" }
  }
  viewer_certificate { cloudfront_default_certificate = true }
  tags = { Name = "school-site" }
}
