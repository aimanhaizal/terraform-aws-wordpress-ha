mock_provider "aws" {
  mock_data "aws_ssm_parameter" {
    defaults = { value = "ami-0123456789abcdef0" }
  }
}
variables {
  certificate_arn        = "arn:aws:acm:ap-southeast-1:123456789012:certificate/11111111-1111-1111-1111-111111111111"
  origin_token           = "mock-only-placeholder-for-tests-123456"
  origin_hostname        = "origin.example.org"
  application_enabled    = true
  instance_type          = "t3.micro"
  region                 = "ap-southeast-1"
  site_domain            = "mock.cloudfront.net"
  auth_secret_arn        = "arn:aws:secretsmanager:ap-southeast-1:123456789012:secret:school/auth-test01"
  application_secret_arn = "arn:aws:secretsmanager:ap-southeast-1:123456789012:secret:school/db-test01"
  database_name          = "wordpress"
  database_endpoint      = "mock.example.org:3306"
  efs_id                 = "fs-01234567"
  access_point_id        = "fsap-01234567"
  instance_profile_name  = "school"
  security_group_ids     = { alb = "sg-01234567", ec2 = "sg-12345678" }
  vpc_id                 = "vpc-01234567"
  public_subnet_ids      = ["subnet-11111111", "subnet-22222222"]
  application_subnet_ids = ["subnet-33333333", "subnet-44444444"]
}
run "compute" {
  command = plan
  module { source = "./modules/compute" }
  override_resource {
    target          = aws_autoscaling_group.site[0]
    override_during = plan
    values          = { name = "mock-asg" }
  }
  override_resource {
    target          = aws_lb_target_group.site
    override_during = plan
    values          = { arn = "arn:aws:elasticloadbalancing:ap-southeast-1:123456789012:targetgroup/mock/0123456789abcdef" }
  }
  assert {
    condition = (
      one(aws_autoscaling_group.site[0].target_group_arns) == aws_lb_target_group.site.arn &&
      aws_lb_listener_rule.verified.action[0].target_group_arn == aws_lb_target_group.site.arn &&
      aws_autoscaling_group.site[0].min_size == 1 &&
      aws_autoscaling_group.site[0].desired_capacity == 2 &&
      aws_autoscaling_group.site[0].max_size == 4 &&
      aws_autoscaling_group.site[0].health_check_type == "ELB" &&
      aws_autoscaling_group.site[0].health_check_grace_period == 1200 &&
      toset(aws_autoscaling_group.site[0].vpc_zone_identifier) == toset(var.application_subnet_ids)
    )
    error_message = "Check private placement, health and ASG sizing."
  }
  assert {
    condition = (
      aws_launch_template.site.metadata_options[0].http_tokens == "required" &&
      aws_launch_template.site.metadata_options[0].http_put_response_hop_limit == 1 &&
      tostring(one(aws_launch_template.site.network_interfaces).associate_public_ip_address) == "false" &&
      contains(one(aws_launch_template.site.network_interfaces).security_groups, var.security_group_ids.ec2) &&
      tostring(one(aws_launch_template.site.block_device_mappings).ebs[0].encrypted) == "true" &&
      one(aws_launch_template.site.block_device_mappings).ebs[0].volume_type == "gp3" &&
      aws_launch_template.site.iam_instance_profile[0].name == var.instance_profile_name &&
      length(aws_launch_template.site.user_data) < 21844 &&
      strcontains(local.bootstrap, var.site_domain) &&
      !strcontains(local.bootstrap, var.origin_token)
    )
    error_message = "Check launch template, bootstrap size and token isolation."
  }
  assert {
    condition = (
      !aws_lb.site.internal &&
      toset(aws_lb.site.subnets) == toset(var.public_subnet_ids) &&
      contains(aws_lb.site.security_groups, var.security_group_ids.alb) &&
      aws_lb_listener.https.port == 443 && aws_lb_listener.https.protocol == "HTTPS" &&
      aws_lb_listener.https.certificate_arn == var.certificate_arn &&
      aws_lb_listener.https.default_action[0].fixed_response[0].status_code == "403" &&
      aws_lb_listener_rule.verified.action[0].type == "forward" &&
      one(one(aws_lb_listener_rule.verified.condition).http_header).http_header_name == "X-School-Origin" &&
      one(one(one(aws_lb_listener_rule.verified.condition).http_header).values) == var.origin_token &&
      aws_lb_target_group.site.protocol == "HTTP" && aws_lb_target_group.site.port == 80 &&
      aws_lb_target_group.site.health_check[0].path == "/ready.php" &&
      aws_lb_target_group.site.health_check[0].matcher == "200"
    )
    error_message = "Check HTTPS listener, origin verification and readiness."
  }
  assert {
    condition = (
      length(aws_cloudwatch_metric_alarm.cpu) == 2 &&
      alltrue([for direction, alarm in aws_cloudwatch_metric_alarm.cpu :
        alarm.namespace == "AWS/EC2" && alarm.metric_name == "CPUUtilization" &&
        alarm.statistic == "Average" && alarm.dimensions["AutoScalingGroupName"] == "mock-asg" &&
        alarm.period == 300 && alarm.evaluation_periods == 6 && alarm.datapoints_to_alarm == 6 &&
        alarm.treat_missing_data == "notBreaching" &&
        alarm.comparison_operator == (direction == "out" ? "GreaterThanThreshold" : "LessThanThreshold") &&
        alarm.threshold == (direction == "out" ? 80 : 40) &&
        aws_autoscaling_policy.cpu[direction].adjustment_type == "ChangeInCapacity" &&
        aws_autoscaling_policy.cpu[direction].cooldown == 300 &&
        aws_autoscaling_policy.cpu[direction].scaling_adjustment == (direction == "out" ? 1 : -1)
      ])
    )
    error_message = "Require six five-minute samples and exact directional policies."
  }
}
run "cdn" {
  command = plan
  module { source = "./modules/cdn" }
  assert {
    condition = (
      aws_cloudfront_distribution.site.is_ipv6_enabled &&
      aws_cloudfront_distribution.site.viewer_certificate[0].cloudfront_default_certificate &&
      one(aws_cloudfront_distribution.site.origin).domain_name == var.origin_hostname &&
      one(aws_cloudfront_distribution.site.origin).custom_origin_config[0].origin_protocol_policy == "https-only" &&
      one(one(aws_cloudfront_distribution.site.origin).custom_origin_config[0].origin_ssl_protocols) == "TLSv1.2" &&
      one(one(aws_cloudfront_distribution.site.origin).custom_header).name == "X-School-Origin" &&
      one(one(aws_cloudfront_distribution.site.origin).custom_header).value == var.origin_token
    )
    error_message = "Check viewer and verified origin TLS."
  }
  assert {
    condition = (
      aws_cloudfront_distribution.site.default_cache_behavior[0].viewer_protocol_policy == "redirect-to-https" &&
      aws_cloudfront_distribution.site.default_cache_behavior[0].cache_policy_id == "4135ea2d-6df8-44a3-9df3-4b5a84be39ad" &&
      aws_cloudfront_distribution.site.default_cache_behavior[0].origin_request_policy_id == "b689b0a8-53d0-40ab-baf2-68738e2966ac" &&
      contains(aws_cloudfront_distribution.site.default_cache_behavior[0].allowed_methods, "POST") &&
      length(aws_cloudfront_distribution.site.ordered_cache_behavior) == 2 &&
      alltrue([for b in aws_cloudfront_distribution.site.ordered_cache_behavior :
        contains(["wp-includes/css/dashicons.min.css", "wp-includes/js/jquery/jquery.min.js"], b.path_pattern) &&
        b.viewer_protocol_policy == "redirect-to-https" && b.compress &&
      b.cache_policy_id == "658327ea-f89d-4fab-a63d-7e88639e58f6"])
    )
    error_message = "Keep dynamic routes uncached and isolate public static files."
  }
}
run "integrated" {
  command = plan
  override_resource {
    target          = aws_secretsmanager_secret.authentication
    override_during = plan
    values          = { arn = "arn:aws:secretsmanager:ap-southeast-1:123456789012:secret:school/auth-test01" }
  }
  override_resource {
    target          = module.compute.aws_lb.site
    override_during = plan
    values = {
      dns_name = "mock.elb.amazonaws.com"
      arn      = "arn:aws:elasticloadbalancing:ap-southeast-1:123456789012:loadbalancer/app/mock/0123456789abcdef"
    }
  }
  override_resource {
    target          = module.compute.aws_autoscaling_group.site[0]
    override_during = plan
    values          = { name = "mock-asg" }
  }
  override_resource {
    target          = module.cdn.aws_cloudfront_distribution.site
    override_during = plan
    values          = { domain_name = "mock.cloudfront.net" }
  }
  assert {
    condition = (
      output.alb_dns_name == "mock.elb.amazonaws.com" && output.asg_name == "mock-asg" &&
      output.cloudfront_domain == "mock.cloudfront.net" && output.origin_hostname == var.origin_hostname &&
      aws_secretsmanager_secret_version.authentication.secret_string_wo_version == 1 &&
      jsondecode(aws_iam_role_policy.authentication.policy).Statement == [{
        Effect   = "Allow"
        Action   = "secretsmanager:GetSecretValue"
        Resource = "arn:aws:secretsmanager:ap-southeast-1:123456789012:secret:school/auth-test01"
      }]
    )
    error_message = "Check integrated outputs and exact authentication secret read."
  }
}
run "staged" {
  command = plan
  variables { application_enabled = false }
  assert {
    condition     = output.asg_name == null
    error_message = "Staging must withhold application capacity."
  }
}

run "reject_origin_wildcard" {
  command = plan
  variables { origin_token = "mock-only-placeholder-with-wildcard-*" }
  expect_failures = [var.origin_token]
}

run "reject_aws_origin" {
  command = plan
  variables { origin_hostname = "mock.ap-southeast-1.elb.amazonaws.com" }
  expect_failures = [var.origin_hostname]
}

run "reject_invalid_certificate" {
  command = plan
  variables { certificate_arn = "arn:aws:acm:ap-southeast-1:123456789012:certificate/------------------------------------" }
  expect_failures = [var.certificate_arn]
}
