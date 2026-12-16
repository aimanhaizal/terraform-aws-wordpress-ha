data "aws_ssm_parameter" "al2023" {
  with_decryption = false
  name            = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}
locals {
  bootstrap = templatefile("${path.module}/bootstrap.sh.tftpl", {
    filesystem   = var.efs_id
    access_point = var.access_point_id
    db_secret    = var.application_secret_arn
    auth_secret  = var.auth_secret_arn
    region       = var.region
    db_host      = split(":", var.database_endpoint)[0]
    db_name      = var.database_name
    domain       = var.site_domain
    config       = file("${path.module}/runtime/wp-config.php")
    ready        = file("${path.module}/runtime/ready.php")
    common       = file("${path.module}/runtime/common.php")
    seed         = file("${path.module}/runtime/seed.sh")
    entry        = file("${path.module}/runtime/entry.sh")
  })
}
resource "aws_launch_template" "site" {
  name_prefix   = "school-wp-"
  image_id      = nonsensitive(data.aws_ssm_parameter.al2023.value)
  instance_type = var.instance_type
  user_data     = base64gzip(local.bootstrap)
  iam_instance_profile { name = var.instance_profile_name }
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }
  network_interfaces {
    device_index                = 0
    associate_public_ip_address = false
    security_groups             = [var.security_group_ids.ec2]
  }
  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      encrypted             = true
      volume_type           = "gp3"
      volume_size           = 16
      delete_on_termination = true
    }
  }
  dynamic "tag_specifications" {
    for_each = ["instance", "volume"]
    content {
      resource_type = tag_specifications.value
      tags          = { Name = "school-wordpress" }
    }
  }
  tags = { Name = "school-template" }
}
resource "aws_autoscaling_group" "site" {
  count                     = var.application_enabled ? 1 : 0
  name_prefix               = "school-wp-"
  min_size                  = 1
  desired_capacity          = 2
  max_size                  = 4
  vpc_zone_identifier       = var.application_subnet_ids
  target_group_arns         = [aws_lb_target_group.site.arn]
  health_check_type         = "ELB"
  health_check_grace_period = 1200
  default_cooldown          = 300
  launch_template {
    id      = aws_launch_template.site.id
    version = aws_launch_template.site.latest_version
  }
  tag {
    key                 = "Name"
    value               = "school-wordpress"
    propagate_at_launch = true
  }
  lifecycle { ignore_changes = [desired_capacity] }
  depends_on = [aws_lb_listener_rule.verified]
}
