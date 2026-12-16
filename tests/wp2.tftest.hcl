mock_provider "aws" {
  mock_data "aws_ec2_managed_prefix_list" {
    defaults = { id = "pl-0123456789abcdef0" }
  }
}

run "integrated" {
  variables {
    origin_hostname = "origin.example.org"
    certificate_arn = "arn:aws:acm:ap-southeast-1:123456789012:certificate/11111111-1111-1111-1111-111111111111"
    origin_token    = "mock-only-placeholder-for-tests-123456"
  }
  command = plan
  override_resource {
    target          = module.database.aws_secretsmanager_secret.application
    override_during = plan
    values          = { arn = "arn:aws:secretsmanager:ap-southeast-1:123456789012:secret:school/wordpress-test01" }
  }
  assert {
    condition = jsondecode(aws_iam_role_policy.application.policy).Statement == [{
      Effect   = "Allow"
      Action   = "secretsmanager:GetSecretValue"
      Resource = "arn:aws:secretsmanager:ap-southeast-1:123456789012:secret:school/wordpress-test01"
    }]
    error_message = "Application role must only read its own credentials."
  }
  assert {
    condition = (
      length(output.application_subnet_ids) == 2 &&
      length(output.public_subnet_ids) == 2 &&
      output.database_name == "wordpress" &&
      length(output.security_group_ids) == 4
    )
    error_message = "Root interfaces are incomplete."
  }
}

run "network" {
  command = plan
  module { source = "./modules/network" }
  variables {
    availability_zones = ["ap-southeast-1a", "ap-southeast-1b"]
    subnet_cidrs = {
      public      = ["10.0.0.0/24", "10.0.1.0/24"]
      application = ["10.0.10.0/24", "10.0.11.0/24"]
      database    = ["10.0.20.0/24", "10.0.21.0/24"]
    }
  }
  override_resource {
    target          = aws_route_table.tier["public"]
    override_during = plan
    values          = { id = "rtb-00000001" }
  }
  override_resource {
    target          = aws_route_table.tier["application"]
    override_during = plan
    values          = { id = "rtb-00000002" }
  }
  override_resource {
    target          = aws_route_table.tier["database"]
    override_during = plan
    values          = { id = "rtb-00000003" }
  }
  assert {
    condition = (
      aws_route.internet.route_table_id == "rtb-00000001" &&
      aws_route.application.route_table_id == "rtb-00000002" &&
      alltrue([for key, assoc in aws_route_table_association.tier :
        assoc.route_table_id == lookup({
          public      = "rtb-00000001"
          application = "rtb-00000002"
          database    = "rtb-00000003"
        }, split("-", key)[0])
      ])
    )
    error_message = "Route tables must separate public, NAT and local-only tiers."
  }
  assert {
    condition = (
      aws_vpc.site.enable_dns_support &&
      aws_vpc.site.enable_dns_hostnames &&
      aws_vpc.site.cidr_block == "10.0.0.0/16" &&
      length(aws_subnet.tier) == 6 &&
      alltrue([for s in aws_subnet.tier : !s.map_public_ip_on_launch]) &&
      length(aws_route_table_association.tier) == 6 &&
      length(aws_route_table.tier) == 3 &&
      aws_route.internet.destination_cidr_block == "0.0.0.0/0" &&
      aws_route.application.destination_cidr_block == "0.0.0.0/0"
    )
    error_message = "Check VPC DNS, subnet exposure and routing."
  }
  assert {
    condition = (
      length(aws_network_acl.tier) == 3 &&
      alltrue([for r in aws_network_acl_rule.tcp : r.protocol == "tcp" &&
        r.from_port > 0 &&
      r.rule_action == "allow"]) &&
      alltrue([for k, r in aws_network_acl_rule.tcp : contains(var.subnet_cidrs.application, r.cidr_block) &&
        (r.egress ? r.from_port == 1024 &&
          r.to_port == 65535 : r.from_port == 3306 &&
      r.to_port == 3306) if startswith(k, "database-")])
    )
    error_message = "Require scoped TCP ACLs and isolated MySQL paths."
  }
  assert {
    condition = (
      alltrue([for k in ["public-inbound-returns-0", "public-outbound-returns-0", "application-inbound-returns-0", "application-outbound-returns-0", "database-outbound-returns-0"] : aws_network_acl_rule.tcp[k].from_port == 1024 && aws_network_acl_rule.tcp[k].to_port == 65535]) &&
      aws_network_acl_rule.tcp["application-inbound-http-0"].from_port == 80 &&
      aws_network_acl_rule.tcp["application-outbound-https-0"].to_port == 443 &&
      aws_network_acl_rule.tcp["application-outbound-nfs-0"].to_port == 2049
    )
    error_message = "Missing service or return traffic."
  }
}
run "reject_overlap" {
  command = plan
  module { source = "./modules/network" }
  variables {
    availability_zones = ["ap-southeast-1a", "ap-southeast-1b"]
    subnet_cidrs = {
      public      = ["10.0.0.0/24", "10.0.1.0/24"]
      application = ["10.0.0.0/24", "10.0.11.0/24"]
      database    = ["10.0.20.0/24", "10.0.21.0/24"]
    }
  }
  expect_failures = [var.subnet_cidrs]
}
run "security" {
  command = plan
  module { source = "./modules/security" }
  variables { vpc_id = "vpc-0123456789abcdef0" }
  assert {
    condition = (
      data.aws_ec2_managed_prefix_list.cloudfront.name == "com.amazonaws.global.cloudfront.origin-facing" &&
      aws_vpc_security_group_ingress_rule.cloudfront.from_port == 443 &&
      aws_vpc_security_group_ingress_rule.cloudfront.to_port == 443 &&
      aws_vpc_security_group_egress_rule.https.to_port == 443 &&
      length(aws_vpc_security_group_ingress_rule.internal) == 3 &&
      length(aws_vpc_security_group_egress_rule.internal) == 3 &&
      alltrue([for k, p in { http = 80, mysql = 3306, nfs = 2049 } : aws_vpc_security_group_ingress_rule.internal[k].from_port == p &&
      aws_vpc_security_group_egress_rule.internal[k].to_port == p])
    )
    error_message = "Unexpected service exposure."
  }
  assert {
    condition = (
      endswith(aws_iam_role_policy_attachment.ssm.policy_arn, "/AmazonSSMManagedInstanceCore") &&
      jsondecode(aws_iam_role.application.assume_role_policy).Statement[0].Principal.Service == "ec2.amazonaws.com"
    )
    error_message = "Require EC2 trust and SSM."
  }
}
run "database" {
  command = plan
  module { source = "./modules/database" }
  variables {
    subnet_ids        = ["subnet-01234567", "subnet-12345678"]
    security_group_id = "sg-01234567"
    settings          = { engine_version = "8.4", instance_class = "db.t4g.micro", allocated_storage = 20, name = "wordpress" }
  }
  assert {
    condition = (
      aws_db_instance.wordpress.engine == "mysql" &&
      aws_db_instance.wordpress.multi_az &&
      !aws_db_instance.wordpress.publicly_accessible &&
      aws_db_instance.wordpress.storage_encrypted &&
      aws_db_instance.wordpress.manage_master_user_password &&
      aws_db_instance.wordpress.backup_retention_period == 7 &&
      aws_db_instance.wordpress.deletion_protection &&
      !aws_db_instance.wordpress.skip_final_snapshot &&
      aws_secretsmanager_secret_version.application.secret_string_wo_version == 1 &&
      length(aws_db_subnet_group.private.subnet_ids) == 2
    )
    error_message = "Database isolation, credential or recovery settings incorrect."
  }
}
run "storage" {
  command = plan
  module { source = "./modules/storage" }
  variables {
    subnet_ids        = ["subnet-01234567", "subnet-12345678"]
    security_group_id = "sg-01234567"
    role_arn          = "arn:aws:iam::123456789012:role/test"
  }
  override_resource {
    target          = aws_efs_file_system.content
    override_during = plan
    values          = { arn = "arn:aws:elasticfilesystem:ap-southeast-1:123456789012:file-system/fs-01234567" }
  }
  override_resource {
    target          = aws_efs_access_point.content
    override_during = plan
    values          = { arn = "arn:aws:elasticfilesystem:ap-southeast-1:123456789012:access-point/fsap-01234567" }
  }
  assert {
    condition = (
      jsondecode(aws_efs_file_system_policy.transport.policy).Statement[0].Principal.AWS == var.role_arn &&
      jsondecode(aws_efs_file_system_policy.transport.policy).Statement[0].Condition.StringEquals["elasticfilesystem:AccessPointArn"] == aws_efs_access_point.content.arn &&
      jsondecode(aws_efs_file_system_policy.transport.policy).Statement[1].Effect == "Deny" &&
      jsondecode(aws_efs_file_system_policy.transport.policy).Statement[1].Condition.BoolIfExists["aws:SecureTransport"] == "false" &&
      jsondecode(aws_efs_file_system_policy.transport.policy).Statement[2].Effect == "Deny" &&
      jsondecode(aws_efs_file_system_policy.transport.policy).Statement[2].Condition.StringNotEqualsIfExists["elasticfilesystem:AccessPointArn"] == aws_efs_access_point.content.arn
    )
    error_message = "Require IAM role, content access point and transport encryption."
  }
  assert {
    condition = (
      aws_efs_file_system.content.encrypted &&
      length(aws_efs_mount_target.application) == 2 &&
      alltrue([for i, t in aws_efs_mount_target.application : t.subnet_id == var.subnet_ids[i] &&
      contains(t.security_groups, var.security_group_id)]) &&
      aws_efs_access_point.content.root_directory[0].path == "/wp-content" &&
      aws_efs_access_point.content.posix_user[0].uid == 33
    )
    error_message = "Check EFS encryption, targets and POSIX configuration."
  }
}
