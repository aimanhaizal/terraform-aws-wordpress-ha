# Test plan and results

## Scope and environment

The objectives were to check the Terraform graph, service configuration, privilege boundaries, scaling thresholds, bootstrap packaging and the completeness of an authenticated first-creation plan. **No AWS infrastructure was deployed.** Runtime acceptance tests are proposed separately.

Terraform 1.17.3 on linux_amd64 used hashicorp/aws 6.75.0, the local backend and the default workspace. The real plan targeted ap-southeast-1. The local checks used Bash and Python 3. Follow the [reproduction guide](deployment-guide.md) to repeat them.

## Static and local checks

| Check | Method and observation | Result |
|---|---|---|
| Formatting | Recursive formatting updated three files. The follow-up recursive check exited 0. [Transcript](../evidence/format.txt) | Passed |
| Configuration | Terraform validation with the installed schema exited 0. No graph cycle reported. [Transcript](../evidence/validate.txt) | Passed |
| Test inventory | Checked both test files for mocked AWS and explicit plan mode before execution | Passed |
| Bootstrap | Rendered the real template and runtime files with synthetic identifiers in an empty provider-free Terraform console. Compressed sample measured 4,008 bytes | Passed |
| Shell syntax | bash -n on the rendered outer script, embedded host service startup, container entrypoint and seed helper | Passed |
| Secret and mount checks | Checked synthetic references, escaped shell expansion, absence of tracing, EFS mount options and repeated mount guards | Passed |
| Seed conflict | A mismatched existing file produced the expected refusal. The file survived and no ready marker appeared | Passed |
| Seed retry | Retried against a partial local tree with a stale staging directory. Missing nested files appeared and unrelated content survived | Passed |
| Seed repeat | Repeated publication succeeded with a valid marker | Passed |
| Git exclusions | Checked representative state, backup, plan, variable, credential, raw evidence and provider paths | Passed |
| PHP syntax | No local PHP CLI was available. Container startup includes lint checks but was not run | Pending |

[Local transcript](../evidence/local.txt) · [Test helper](../../tests/check_local.py). The file publisher ran only on disposable local fixtures. No Docker, EFS, cloud-init, service startup or concurrent NFS execution occurred.

## Terraform native tests

The two files mock the sole AWS provider. Every run explicitly selects `command = plan`. Known synthetic values allow comparison of selected references that would otherwise remain unknown. A negative case passes when the intended variable validation rejects its input.

| Suite | Run | What was checked | Result |
|---|---|---|---|
| Foundation | integrated | Root subnet, database and group interfaces and the application policy's exact secret read | Passed |
| Foundation | network | Tier-to-route-table mapping, VPC DNS, subnet exposure, ACL restrictions and return ports | Passed |
| Foundation | reject_overlap | Duplicate subnet CIDR rejected | Passed |
| Foundation | security | CloudFront list name, HTTPS and internal service ports, EC2 trust and SSM attachment | Passed |
| Foundation | database | MySQL, private encrypted Multi-AZ settings, managed credentials, version, subnet count, backups and deletion safeguards | Passed |
| Foundation | storage | Encryption, mount target subnets and groups, access point identity, role and policy conditions | Passed |
| Integration | compute | Group bounds, private placement, target binding, template controls, token isolation, HTTPS default denial, header forwarding, readiness and both scaling rules | Passed |
| Integration | cdn | Default certificate, IPv6, viewer redirects, origin TLS and header, dynamic policy IDs, POST and exact static paths | Passed |
| Integration | integrated | Root ALB, ASG, origin and distribution outputs, authentication version and exact secret policy | Passed |
| Integration | staged | Activation disabled produces a null group name | Passed |
| Integration | reject_origin_wildcard | Wildcard token rejected | Passed |
| Integration | reject_aws_origin | AWS-owned ALB hostname rejected | Passed |
| Integration | reject_invalid_certificate | Malformed certificate identifier rejected | Passed |

**13 passed, 0 failed.** [Full results](../evidence/tests.txt) · [Foundation suite](../../tests/wp2.tftest.hcl) · [Integration suite](../../tests/wp3.tftest.hcl). These checks exercise configuration logic without live service behaviour.

## Real-provider plan

**Passed, 15 December 2026 MYT.** A named planning profile and the actual AWS provider were used with no prior state. The private variable file enabled the full ASG and supplied a disposable origin token, illustrative origin.example.org and a synthetic Singapore certificate ARN. The non-interactive plan returned detailed exit code 2, indicating proposed changes. No binary plan was saved.

```text
Plan: 87 to add, 0 to change, 0 to destroy.
```

| Scope | Managed additions | Breakdown |
|---|---:|---|
| Root | 4 | Two role policies, one secret and one version |
| network | 48 | VPC, six subnets, IGW, EIP, NAT, three route tables, two routes, six associations, three ACLs and 24 ACL rules |
| security | 15 | Four groups, eight directional rules, role, profile and SSM attachment |
| database | 4 | Instance, subnet group, secret and version |
| storage | 5 | Filesystem, two mount targets, access point and policy |
| compute | 10 | ALB, target group, listener, rule, launch template, group, two policies and two alarms |
| cdn | 1 | CloudFront distribution |
| **Total** | **87** | **Distinct planned creation addresses** |

The prefix-list lookup and two ephemeral generators completed. **Pending:** Terraform deferred the AL2023 SSM read because of module dependencies. The AMI and user data were unknown in this plan. Sensitive origin and condition blocks were suppressed. Review their source and mocked assertions separately. The plan did not verify the illustrative DNS or certificate, or establish that provisioning would succeed.

[Sanitised plan](../evidence/terraform-plan.txt) · [Redactions and methodology](../evidence/plan-summary.md) · [Project requirements](../requirements.md)

## Proposed runtime acceptance tests

Run only in a separately authorised environment after private installation. Use synthetic site content and test identities. Capture timestamps, non-sensitive status codes, health transitions, metric periods and capacity history. Record failures before retrying. Restore test fixtures and verify service health after each controlled fault.

| Area | Procedure and acceptance criterion | Status |
|---|---|---|
| Bootstrap | Launch in both AZs, confirm AMI architecture, TLS downloads, PHP lint, service startup, reboot and SSM access without SSH | Not executed |
| HTTPS | Request the viewer URL over HTTP and HTTPS. Verify redirect, trusted viewer chain, correct origin DNS, certificate SAN and TLS 1.2 origin handshake | Not executed |
| Origin access | Confirm ordinary internet clients cannot reach the ALB. From an authorised CloudFront path verify missing or wrong header returns 403 and a valid header forwards | Not executed |
| ALB health | Verify two healthy targets and /ready.php 200. Isolate a dependency on one target, observe 503 or timeout, unhealthy transition and recovery without accepting an installer or redirect as healthy | Not executed |
| WordPress | Sign in, create and retrieve a test post and change targets. Check shared session, canonical HTTPS URLs, no redirect loop and no public installer | Not executed |
| EFS | Start instances concurrently, interrupt seeding, retry and compare files. Upload on A and read on B. Verify missing mount prevents startup, and wrong access point, plaintext and unauthorised role are denied | Not executed |
| RDS | Check nonempty cipher on the app connection. Reject plaintext, wrong CA and hostname for readiness and WordPress itself. Verify schema-only grants and writer reconnection after controlled failover | Not executed |
| Isolation | Check 80 only from ALB, 3306 and 2049 only from application group, no public instance IPs, no SSH or DB default route, and permitted HTTPS return traffic from both zones | Not executed |
| IAM | Verify authorisation for only the two required secret reads. Evaluate denial for master and unrelated secrets without retrieving their payloads. Check metadata v1 denial and SSM operator restrictions | Not executed |
| Cache | Repeat both exact assets and observe cache hits. Compare two sessions across login, admin, API, query strings, POST and wp-content. No private response may be reused | Not executed |
| Scale out | Hold group Average CPUUtilization above 80% for six complete 300-second periods. Confirm GreaterThanThreshold, +1 after evaluation, 300-second cooldown and max 4 | Not executed |
| Scale in | Hold the group average below 40% for six complete 300-second periods. Confirm LessThanThreshold, −1 after evaluation, cooldown and min 1 | Not executed |
| Scaling boundaries | Check exactly 80% and 40%, five breaching periods with a non-breach, and missing data handling. Confirm no threshold breach at equality and no routine desired-capacity reset | Not executed |
| Recovery | Exercise backup restoration, EFS content recovery and the first-zone NAT outage in isolation. Measure downtime and document loss of external dependencies | Not executed |
