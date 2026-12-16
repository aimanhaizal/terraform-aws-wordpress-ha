# terraform-aws-wordpress-ha

A modular Terraform design for running WordPress across two Availability Zones in AWS. The project separates replaceable EC2 instances from persistent content, restricts access between network tiers and tests infrastructure changes before deployment.

**Planned and validated, never deployed.** Terraform validation and all 13 mocked tests passed. A real AWS provider plan for Singapore proposed **87 additions, 0 changes and 0 destructions**. Availability, failover and application behaviour remain untested.

## Technology stack

| Category | Technologies |
|---|---|
| Infrastructure as Code | Terraform |
| Cloud platform | AWS |
| Networking and edge | VPC, Application Load Balancer, CloudFront, Route Tables, Network ACLs |
| Compute and scaling | EC2, Auto Scaling, CloudWatch |
| Database and storage | RDS for MySQL, EFS |
| Identity and security | IAM, Security Groups, Systems Manager, Secrets Manager, ACM |
| Application runtime | WordPress, Docker, PHP |

## Architecture

```mermaid
flowchart LR
  Users[Visitors] -->|HTTPS| CF[CloudFront]
  CF -->|HTTPS 443| ALB[Application Load Balancer]
  ALB -->|HTTP 80| WP[Private EC2 Auto Scaling group]
  WP -->|MySQL TLS 3306| DB[(RDS MySQL writer)]
  DB ==>|Replication| Standby[(Standby)]
  WP -->|NFS over TLS 2049| EFS[(Regional EFS)]
```

CloudFront caches two public WordPress assets and forwards dynamic requests without caching. The ALB checks a shared origin header before forwarding requests to healthy targets. Each instance runs WordPress in Docker and mounts only `wp-content` from EFS.

The group starts with two instances and scales between one and four. Six consecutive five-minute periods of average CPU above 80% add one instance. Six periods below 40% remove one. At minimum capacity a single application host serves the site. Both zones also share one NAT gateway for outbound internet access.

[Detailed system and module diagrams](docs/reference/diagrams.md) · [Network and security controls](docs/reference/architecture-and-security.md)

## AWS services and Terraform modules

| Module | Responsibilities |
|---|---|
| [network](modules/network/) | Amazon VPC, six subnets, routes, network ACLs, internet gateway and NAT gateway |
| [security](modules/security/) | Security groups, EC2 IAM role and instance profile, Systems Manager access without SSH |
| [database](modules/database/) | Private Multi-AZ RDS MySQL, automated backups and a separate application login secret in Secrets Manager |
| [storage](modules/storage/) | Encrypted Amazon EFS, one mount target per zone and a shared access point |
| [compute](modules/compute/) | ALB with an existing ACM certificate, EC2 launch template, Auto Scaling policies and CloudWatch CPU alarms |
| [cdn](modules/cdn/) | CloudFront distribution, origin TLS, request forwarding and cache behaviours |

The [root module](main.tf) connects the six modules, creates a shared authentication seed and grants the instance role access to the two application secrets. See the [input and output reference](docs/reference/module-reference.md).

## Run the local checks

Use a Git checkout, Terraform 1.17.3, Bash and Python 3. The lock file selects AWS provider 6.75.0. Initialisation needs provider registry access or a local mirror. These checks require no AWS credentials.

```sh
umask 077
mkdir -p evidence
terraform init -backend=false
terraform fmt -check -recursive
terraform validate -no-color
python3 tests/check_local.py
terraform test -no-color
```

## Example configuration

The project targets `ap-southeast-1`. Start with [terraform.tfvars.example](terraform.tfvars.example). For example, the following settings keep the application group inactive during database preparation.

```hcl
aws_region          = "ap-southeast-1"
instance_type       = "t3.micro"
application_enabled = false
```

An authenticated plan also needs `origin_hostname`, `certificate_arn` and a privately supplied `origin_token`. The example hostname and ARN are illustrative. Keep real inputs, local state and raw plans private because the origin token can persist in them.

A deployment would require an owned origin DNS name, a matching regional ACM certificate, a dedicated MySQL login and a privately installed WordPress schema. Enable the group only after setup. The recorded plan used `application_enabled = true` to include scaling resources.

## Validation and limitations

| Check | Recorded result |
|---|---|
| [Formatting](docs/evidence/format.txt) and [validation](docs/evidence/validate.txt) | Passed |
| [Terraform tests](docs/evidence/tests.txt) | 13 passed, 0 failed with mocked AWS and plan-only execution |
| [Bootstrap checks](docs/evidence/local.txt) | Template rendering, Bash syntax and local file recovery fixtures passed. PHP lint pending |
| [Real-provider plan](docs/evidence/plan-summary.md) | Exit code 2. The AMI lookup was deferred and the example certificate and DNS were unverified |

The ALB-to-instance hop uses HTTP within security group boundaries. The MySQL TLS integration depends on a version-specific WordPress change. Verify certificate rejection, shared storage, scaling and recovery in an authorised environment before relying on this design.

[Design requirements](docs/requirements.md) · [Test coverage and runtime checks](docs/reference/test-plan-and-results.md) · [Configuration and deployment prerequisites](docs/reference/deployment-guide.md) · [Planning guide](docs/real-provider-plan.md)
