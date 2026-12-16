resource "aws_lb" "site" {
  name_prefix                = "sch-"
  internal                   = false
  load_balancer_type         = "application"
  subnets                    = var.public_subnet_ids
  security_groups            = [var.security_group_ids.alb]
  drop_invalid_header_fields = true
  tags                       = { Name = "school-alb" }
}
resource "aws_lb_target_group" "site" {
  name_prefix          = "wp-"
  port                 = 80
  protocol             = "HTTP"
  target_type          = "instance"
  vpc_id               = var.vpc_id
  deregistration_delay = 60
  health_check {
    enabled             = true
    protocol            = "HTTP"
    path                = "/ready.php"
    matcher             = "200"
    interval            = 30
    timeout             = 8
    healthy_threshold   = 2
    unhealthy_threshold = 5
  }
  lifecycle { create_before_destroy = true }
}
resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.site.arn
  port              = 443
  protocol          = "HTTPS"
  certificate_arn   = var.certificate_arn
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  default_action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      status_code  = "403"
      message_body = "Forbidden"
    }
  }
}
resource "aws_lb_listener_rule" "verified" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 10
  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.site.arn
  }
  condition {
    http_header {
      http_header_name = "X-School-Origin"
      values           = [var.origin_token]
    }
  }
}
