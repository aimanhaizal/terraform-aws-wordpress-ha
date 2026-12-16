# Terraform module reference

[Module graph](diagrams.md#terraform-module-structure) · [Full plan](../evidence/terraform-plan.txt) · [Configuration guide](deployment-guide.md)

Counts are managed resource instances in the active plan. Each address below is relative to its module. Multiplicity includes count and for_each expansion. Data sources, ephemeral generators and nested configuration blocks are excluded. Child inputs with no default are required at the module boundary even when root supplies a default. Only origin_token is marked sensitive. All outputs are non-sensitive in Terraform and none contains a secret payload. Treat infrastructure identifiers as private operational metadata.

## Shared types and defaults

- **SubnetPairs** = `object({public=tuple([string,string]), application=tuple([string,string]), database=tuple([string,string])})`. Each pair uses the zone order.
- **MySQL** = `object({engine_version=string, instance_class=string, allocated_storage=number, name=string})`. Storage is in GiB.
- **Site subnets** = public `10.0.0.0/24`, `10.0.1.0/24`, application `10.0.10.0/24`, `10.0.11.0/24`, database `10.0.20.0/24`, `10.0.21.0/24`.
- **Site database** = `engine_version="8.4"`, `instance_class="db.t4g.micro"`, `allocated_storage=20`, `name="wordpress"`.

## Root

Configures the regional AWS provider, calls all six modules and attaches two inline policies to the role from security. One follows the database secret ARN. The other grants access to the shared authentication seed, whose secret and write-only version live here. The ephemeral seed generator is excluded from the managed count. Local state is implicit.

[Inputs](../../variables.tf) · [Outputs](../../outputs.tf) · **4 planned additions**

- [main.tf](../../main.tf) — `aws_iam_role_policy.application` × 1, `aws_secretsmanager_secret.authentication` × 1, `aws_secretsmanager_secret_version.authentication` × 1, `aws_iam_role_policy.authentication` × 1

| Input | Type | Required | Default | Sensitive | Purpose |
|---|---|---|---|---|---|
| `aws_region` | `string` | No | `"ap-southeast-1"` | No | AWS region, currently restricted to Singapore. |
| `availability_zones` | `tuple([string, string])` | No | `["ap-southeast-1a", "ap-southeast-1b"]` | No | Two distinct Singapore AZs in subnet order. |
| `subnet_cidrs` | SubnetPairs | No | Site subnets | No | Six distinct /24 networks in the site VPC, ordered by zone. |
| `database` | MySQL | No | Site database | No | MySQL engine, class, gp3 capacity in GiB and schema name. |
| `origin_hostname` | `string` | Yes | — | No | Owned origin DNS name covered by the regional certificate. |
| `certificate_arn` | `string` | Yes | — | No | Existing validated regional ACM certificate ARN. |
| `origin_token` | `string` | Yes | — | Yes | Random origin verification token. Stored in state. |
| `instance_type` | `string` | No | `"t3.micro"` | No | x86_64 EC2 instance class. |
| `application_enabled` | `bool` | No | `true` | No | Create the ASG and scaling resources after administrative setup. |

| Output | Purpose |
|---|---|
| `vpc_id` | Site VPC ID. |
| `public_subnet_ids` | Public subnet IDs in zone order. |
| `application_subnet_ids` | Application subnet IDs in zone order. |
| `security_group_ids` | Group IDs keyed by alb, ec2, rds and efs. |
| `instance_profile_name` | Launch template IAM profile. |
| `database_endpoint` | MySQL hostname and port. |
| `database_name` | WordPress schema. |
| `application_secret_arn` | Application login secret identifier. |
| `efs_id` | Regional filesystem ID. |
| `access_point_id` | Content access point ID. |
| `cloudfront_domain` | Canonical CloudFront hostname. |
| `alb_dns_name` | DNS record target for the HTTPS origin. |
| `asg_name` | Application group name, null during staging. |
| `origin_hostname` | Create this DNS record pointing at alb_dns_name. |

## network

Creates the DNS-enabled VPC, two subnets per tier, public and application default routes, one NAT gateway with an Elastic IP and three custom ACLs. Both zones share each tier’s routing and ACL policy. The database table retains local routing only. Root supplies ordered zone and CIDR tuples.

[Inputs](../../modules/network/variables.tf) · [Outputs](../../modules/network/outputs.tf) · **48 planned additions**

- [acl.tf](../../modules/network/acl.tf) — `aws_network_acl.tier` × 3, `aws_network_acl_rule.tcp` × 24
- [main.tf](../../modules/network/main.tf) — `aws_vpc.site` × 1, `aws_subnet.tier` × 6, `aws_internet_gateway.site` × 1, `aws_eip.nat` × 1, `aws_nat_gateway.application` × 1, `aws_route_table.tier` × 3, `aws_route.internet` × 1, `aws_route.application` × 1, `aws_route_table_association.tier` × 6

| Input | Type | Required | Default | Sensitive | Purpose |
|---|---|---|---|---|---|
| `availability_zones` | `tuple([string, string])` | Yes | — | No | Two distinct Singapore AZs in subnet order. |
| `subnet_cidrs` | SubnetPairs | Yes | — | No | Six distinct /24 networks in the site VPC, ordered by zone. |

| Output | Purpose |
|---|---|
| `vpc_id` | Site VPC ID. |
| `public_subnet_ids` | Public subnet IDs in zone order. |
| `application_subnet_ids` | Application subnet IDs in zone order. |
| `database_subnet_ids` | Database subnet IDs in zone order. |

## security

Uses the network VPC ID. Looks up the managed CloudFront origin-facing prefix list. Separate ingress and egress rules connect group IDs without cyclic inline references. The EC2 profile waits for the SSM attachment. Root adds application secret permissions after the role and secret identifiers exist.

[Inputs](../../modules/security/variables.tf) · [Outputs](../../modules/security/outputs.tf) · **15 planned additions**

- [iam.tf](../../modules/security/iam.tf) — `aws_iam_role.application` × 1, `aws_iam_role_policy_attachment.ssm` × 1, `aws_iam_instance_profile.application` × 1
- [main.tf](../../modules/security/main.tf) — `aws_security_group.tier` × 4, `aws_vpc_security_group_ingress_rule.cloudfront` × 1, `aws_vpc_security_group_ingress_rule.internal` × 3, `aws_vpc_security_group_egress_rule.internal` × 3, `aws_vpc_security_group_egress_rule.https` × 1

| Input | Type | Required | Default | Sensitive | Purpose |
|---|---|---|---|---|---|
| `vpc_id` | `string` | Yes | — | No | Site VPC ID. |

| Output | Purpose |
|---|---|
| `security_group_ids` | Group IDs keyed by alb, ec2, rds and efs. |
| `role_name` | Application policy attachment target. |
| `role_arn` | EFS client principal. |
| `instance_profile_name` | Launch template IAM profile. |

## database

Uses the isolated subnets from network and the RDS group from security. Owns the DB subnet group, MySQL instance and separate application secret with a write-only version. An ephemeral generator supplies the password. RDS manages the master secret. The application secret output waits for its version. SQL login creation is external.

[Inputs](../../modules/database/variables.tf) · [Outputs](../../modules/database/outputs.tf) · **4 planned additions**

- [main.tf](../../modules/database/main.tf) — `aws_db_subnet_group.private` × 1, `aws_db_instance.wordpress` × 1, `aws_secretsmanager_secret.application` × 1, `aws_secretsmanager_secret_version.application` × 1

| Input | Type | Required | Default | Sensitive | Purpose |
|---|---|---|---|---|---|
| `subnet_ids` | `tuple([string, string])` | Yes | — | No | Two isolated database subnet IDs. |
| `security_group_id` | `string` | Yes | — | No | Dedicated database security group ID. |
| `settings` | MySQL | Yes | — | No | MySQL engine, class, gp3 capacity in GiB and schema name. |

| Output | Purpose |
|---|---|
| `database_endpoint` | MySQL hostname and port. |
| `database_name` | WordPress schema. |
| `application_secret_arn` | Application login secret identifier. |

## storage

Uses application subnets from network and the EFS group and role ARN from security. Creates one mount target per zone. The filesystem ID output waits for both targets and the client policy. The access point fixes the shared directory and POSIX identity.

[Inputs](../../modules/storage/variables.tf) · [Outputs](../../modules/storage/outputs.tf) · **5 planned additions**

- [main.tf](../../modules/storage/main.tf) — `aws_efs_file_system.content` × 1, `aws_efs_mount_target.application` × 2, `aws_efs_access_point.content` × 1, `aws_efs_file_system_policy.transport` × 1

| Input | Type | Required | Default | Sensitive | Purpose |
|---|---|---|---|---|---|
| `subnet_ids` | `tuple([string, string])` | Yes | — | No | Two application subnet IDs. |
| `security_group_id` | `string` | Yes | — | No | Dedicated storage security group ID. |
| `role_arn` | `string` | Yes | — | No | Application role allowed to mount content. |

| Output | Purpose |
|---|---|
| `efs_id` | Regional filesystem ID. |
| `access_point_id` | Content access point ID. |

## cdn

Creates one distribution with a custom HTTPS origin, managed policy IDs and two exact static behaviours. Root supplies the external origin name and shared token. The viewer domain is available to compute without a reverse reference to the ALB.

[Inputs](../../modules/cdn/variables.tf) · [Outputs](../../modules/cdn/outputs.tf) · **1 planned additions**

- [main.tf](../../modules/cdn/main.tf) — `aws_cloudfront_distribution.site` × 1

| Input | Type | Required | Default | Sensitive | Purpose |
|---|---|---|---|---|---|
| `origin_hostname` | `string` | Yes | — | No | Owned origin DNS name covered by the regional certificate. |
| `origin_token` | `string` | Yes | — | Yes | Random origin verification token. Stored in state. |

| Output | Purpose |
|---|---|
| `domain` | Canonical CloudFront hostname. |

## compute

Combines the network, security, database, storage and CDN outputs with root settings. Reads the public AL2023 SSM parameter. The group waits for the forwarding rule. Explicit module dependencies cover the first four child modules, both inline role policies and the authentication secret version. With activation disabled the group, two scaling policies and two alarms are absent.

[Inputs](../../modules/compute/variables.tf) · [Outputs](../../modules/compute/outputs.tf) · **10 planned additions**

- [instances.tf](../../modules/compute/instances.tf) — `aws_launch_template.site` × 1, `aws_autoscaling_group.site` × 1
- [main.tf](../../modules/compute/main.tf) — `aws_lb.site` × 1, `aws_lb_target_group.site` × 1, `aws_lb_listener.https` × 1, `aws_lb_listener_rule.verified` × 1
- [scaling.tf](../../modules/compute/scaling.tf) — `aws_autoscaling_policy.cpu` × 2, `aws_cloudwatch_metric_alarm.cpu` × 2

| Input | Type | Required | Default | Sensitive | Purpose |
|---|---|---|---|---|---|
| `certificate_arn` | `string` | Yes | — | No | Existing validated regional ACM certificate ARN. |
| `origin_token` | `string` | Yes | — | Yes | Random origin verification token. Stored in state. |
| `instance_type` | `string` | Yes | — | No | x86_64 EC2 instance class. |
| `application_enabled` | `bool` | Yes | — | No | Create the ASG and scaling resources after administrative setup. |
| `region` | `string` | Yes | — | No | Region for runtime secret retrieval. |
| `site_domain` | `string` | Yes | — | No | Canonical CloudFront viewer hostname. |
| `auth_secret_arn` | `string` | Yes | — | No | Shared authentication seed ARN. |
| `vpc_id` | `string` | Yes | — | No | VPC for the ALB target group. |
| `public_subnet_ids` | `tuple([string, string])` | Yes | — | No | Two public subnets in zone order for the ALB. |
| `application_subnet_ids` | `tuple([string, string])` | Yes | — | No | Two private subnets for the ASG. |
| `instance_profile_name` | `string` | Yes | — | No | EC2 role profile assigned by the launch template. |
| `security_group_ids` | `object({ alb = string, ec2 = string })` | Yes | — | No | Only the ALB and EC2 keys are consumed from the four-group object. |
| `database_name` | `string` | Yes | — | No | MySQL schema for WordPress. |
| `database_endpoint` | `string` | Yes | — | No | RDS endpoint. Bootstrap extracts the hostname and uses port 3306. |
| `application_secret_arn` | `string` | Yes | — | No | Identifier for runtime application login retrieval. |
| `efs_id` | `string` | Yes | — | No | Filesystem to mount before container startup. |
| `access_point_id` | `string` | Yes | — | No | EFS access point for wp-content. |

| Output | Purpose |
|---|---|
| `alb_dns_name` | DNS record target for the HTTPS origin. |
| `asg_name` | Application group name, null during staging. |
