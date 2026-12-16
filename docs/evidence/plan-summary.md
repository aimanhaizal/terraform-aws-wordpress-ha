# AWS provider plan summary

15 December 2026 MYT · Singapore (ap-southeast-1) · Terraform 1.17.3 · hashicorp/aws 6.75.0

The approved named AWS profile was selected explicitly for a first-creation plan. The default Terraform workspace used the local backend with no prior state, automatic variable files or environment overrides. The full configuration used application_enabled=true. Terraform returned **exit code 2**, a successful plan with proposed changes. No warnings or errors were reported.

```text
Plan: 87 to add, 0 to change, 0 to destroy.
```

[Sanitised CLI transcript](terraform-plan.txt) · [Planning procedure](../real-provider-plan.md) · [Project requirements](../requirements.md)

| Scope | Additions | Included configuration |
| --- | ---: | --- |
| Root | 4 | Two role policies, authentication secret and version |
| network | 48 | VPC, six subnets, internet gateway, NAT and EIP, routing, three ACLs and TCP rules |
| security | 15 | Four security groups, ingress and egress rules, role, profile and SSM attachment |
| database | 4 | MySQL instance, DB subnet group, application secret and version |
| storage | 5 | Regional EFS, access point, policy and two mount targets |
| compute | 10 | ALB, target group, listener and rule, launch template, ASG, two policies and two alarms |
| cdn | 1 | CloudFront distribution |
| **Total** | **87** | **87 distinct planned creation addresses** |

The active group has minimum 1, desired 2 and maximum 4. AWS/EC2 CPUUtilization uses Average and the group name dimension. Both alarms require six of six 300-second periods. Strictly above 80% adds one and strictly below 40% removes one. The launch template and ASG represent managed EC2 capacity. Individual instances are not separate Terraform resources.

## Evidence boundaries

- The managed CloudFront prefix list read completed. Both ephemeral random password generators opened and closed. No existing secret value was retrieved.
- Terraform deferred the public AL2023 SSM parameter read because compute depends on pending changes. AMI, rendered user data, generated endpoints and other computed attributes remain unknown. The deferred read is excluded from the resource counts.
- The illustrative hostname is origin.example.org. The Singapore ACM ARN is a syntactically valid placeholder. Its account and certificate components, the AWS-managed prefix-list ID and database username were replaced with bracketed labels. No actual account ID, IAM user identifier or personal information was identified in the transcript.
- The temporary token was generated privately. Terraform suppressed the sensitive CloudFront origin and ALB rule condition blocks and marked write-only secret fields. No token, password or seed value is included. The origin hostname remains visible as an illustrative input and output. Review the source and separate [mocked assertions](tests.txt) for details hidden by Terraform.
- All 87 creation addresses and the summary were checked against the private capture. No binary plan was saved. This evidence is for review only.

No resources were provisioned. Real DNS, an issued matching certificate, capacity and quota checks, private database login and WordPress installation, and staged activation remain prerequisites. PHP lint, live TLS, storage, traffic, failover and scaling tests are outstanding.
