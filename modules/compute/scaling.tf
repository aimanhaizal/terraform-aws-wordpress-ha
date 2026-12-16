locals {
  scaling = var.application_enabled ? {
    out = { comparison = "GreaterThanThreshold", threshold = 80, adjustment = 1 }
    in  = { comparison = "LessThanThreshold", threshold = 40, adjustment = -1 }
  } : {}
}
resource "aws_autoscaling_policy" "cpu" {
  for_each               = local.scaling
  name                   = "cpu-${each.key}"
  autoscaling_group_name = aws_autoscaling_group.site[0].name
  policy_type            = "SimpleScaling"
  adjustment_type        = "ChangeInCapacity"
  scaling_adjustment     = each.value.adjustment
  cooldown               = 300
}
resource "aws_cloudwatch_metric_alarm" "cpu" {
  for_each            = local.scaling
  alarm_name          = "${aws_autoscaling_group.site[0].name}-cpu-${each.key}"
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  dimensions          = { AutoScalingGroupName = aws_autoscaling_group.site[0].name }
  comparison_operator = each.value.comparison
  threshold           = each.value.threshold
  period              = 300
  evaluation_periods  = 6
  datapoints_to_alarm = 6
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_autoscaling_policy.cpu[each.key].arn]
}
