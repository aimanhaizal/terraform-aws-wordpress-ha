# Architecture and security reference

This guide maps the [system diagram](diagrams.md#system-architecture) to the source. The tables describe the proposed active configuration. Live enforcement remains subject to the [runtime acceptance tests](test-plan-and-results.md).

[Module interfaces](module-reference.md) · [Project requirements](../requirements.md)

## Network topology

The [network module](../../modules/network/main.tf) enables DNS support and hostnames in VPC 10.0.0.0/16. Six unique /24 networks are configured in AZ order. Automatic public IP assignment is off on every subnet. A public route and the ALB's internet-facing configuration provide ingress.

| Tier | ap-southeast-1a | ap-southeast-1b | Routes in addition to VPC-local |
|---|---|---|---|
| Public | 10.0.0.0/24, ALB and NAT | 10.0.1.0/24, ALB | 0.0.0.0/0 through the internet gateway |
| Application | 10.0.10.0/24, EC2 and EFS target | 10.0.11.0/24, EC2 and EFS target | 0.0.0.0/0 through the first public subnet's NAT gateway and EIP |
| Database | 10.0.20.0/24 | 10.0.21.0/24 | None. The database route table has no NAT or internet default |

Viewer IPv6 terminates at CloudFront. The origin design uses IPv4. Instances initiate HTTPS connections through NAT for downloads, secret retrieval and Systems Manager. Private MySQL and NFS traffic stays inside the VPC. AmazonProvidedDNS handles name resolution. Security groups and NACLs cannot filter queries to the VPC resolver.

## Request handling and origin checks

1. A visitor opens the default CloudFront distribution hostname. The viewer policy redirects HTTP to HTTPS and uses the CloudFront default certificate. The distribution accepts IPv6 viewers.
2. The [CDN module](../../modules/cdn/main.tf) caches only GET and HEAD requests for `wp-includes/css/dashicons.min.css` and `wp-includes/js/jquery/jquery.min.js` using CachingOptimized. Both behaviours enable compression. These paths must remain public and invariant because the cache ignores cookies and version query strings. Invalidate them during upgrades.
3. Every other path uses CachingDisabled, including login, administration, API and wp-content requests. AllViewerExceptHostHeader forwards viewer cookies, query strings and application headers while substituting the origin host. The default behaviour permits GET, HEAD, OPTIONS, POST, PUT, PATCH and DELETE. Selected 4xx and 5xx responses have a zero minimum error-cache TTL.
4. On an origin request, CloudFront uses HTTPS 443 with TLS 1.2 to the supplied hostname. External DNS must point that name at the ALB. Its existing regional ACM certificate must match. The illustrative origin.example.org and synthetic ACM ARN prove no ownership or trust. The AWS-generated ALB hostname is the DNS record target.
5. The [ALB](../../modules/compute/main.tf) drops invalid header fields. Its HTTPS listener uses ELBSecurityPolicy-TLS13-1-2-2021-06 and defaults to 403. Priority 10 forwards only matching X-School-Origin requests. The managed CloudFront prefix list limits sources but includes other distributions. The shared header distinguishes the intended origin requests.
6. The ALB terminates TLS and forwards HTTP 80 to instance targets. This leg is plaintext, including the verification header until Apache removes it. The EC2 group limits senders to the ALB. Apache also strips X-Forwarded-Host. WordPress requires the HTTPS forwarded protocol and sets HTTPS, port 443, host, home and site URL from the canonical distribution domain. The independently configured origin name prevents a Terraform cycle.
7. The selected instance uses the current RDS writer endpoint and shared EFS content. Responses return through the ALB and CloudFront. The target group probes /ready.php directly, independent of viewer redirects and listener token matching.

## Compute, readiness and scaling

The [launch template](../../modules/compute/instances.tf) uses the AL2023 x86_64 public SSM parameter, a configurable t3.micro default, an encrypted 16 GiB gp3 root disk deleted on termination, an EC2 instance profile and no SSH key. It disables public IPs, requires IMDSv2 and limits the metadata response hop count to one. The AMI parameter is mutable and its lookup was deferred in the plan.

[Cloud-init](../../modules/compute/bootstrap.sh.tftpl) installs Docker, EFS utilities, AWS CLI v2 and the SSM agent using DNF. It enables a systemd service that waits for networking and Docker and retries after 30 seconds. The official Debian-based `wordpress:7.2.0-php8.4-apache` image provides Apache, PHP and core files. A custom entrypoint checks www-data UID/GID 33, copies core locally and bypasses recursive image ownership changes. Dashboard file updates are disabled. Qualify the image digest, AMI and shared plugin/theme migrations together. New launch template versions do not automatically roll existing instances.

The startup loop makes up to 30 readiness attempts with ten-second sleeps per service run. The [probe](../../modules/compute/runtime/ready.php) checks the shared marker, content writability, core and seed files, application login, negotiated MySQL cipher and canonical siteurl row. It returns HTTP 200 only on success and otherwise defaults to 503. It does not render a full page. The ALB checks every 30 seconds with an eight-second timeout, two successes for health and five failures for unhealthy status. Deregistration delay is 60 seconds.

The active ASG spans both application subnets with **minimum 1, initial desired 2, maximum 4**. ELB health checks have a 1,200-second grace period. Terraform ignores subsequent desired-capacity drift so scaling decisions persist. Staging omits the group and associated policies and alarms until private installation is complete. Persistent dependency failures after the grace period can cause replacement churn.

| [CPU alarm](../../modules/compute/scaling.tf) | Comparison | Period | Evaluation | SimpleScaling action |
|---|---|---|---|---|
| Scale out | GreaterThanThreshold, strictly above 80% | 300 s | 6 breaching datapoints out of 6 periods | ChangeInCapacity +1 |
| Scale in | LessThanThreshold, strictly below 40% | 300 s | 6 breaching datapoints out of 6 periods | ChangeInCapacity −1 |

Both alarms use AWS/EC2 CPUUtilization, Average, with the AutoScalingGroupName dimension. Six complete periods span 30 minutes. Equality does not breach. Missing data is treated as notBreaching. Group and policy cooldowns are 300 seconds. A sustained alarm can lead to further increments within the bounds. At minimum capacity the site can depend on one application host.

## Data durability and transport

**RDS.** The [database module](../../modules/database/main.tf) requests an encrypted private Multi-AZ MySQL 8.4 DB instance, db.t4g.micro with 20 GiB gp3 by default, on TCP 3306. RDS maintains a synchronous standby in another AZ. Only the writer serves application requests. The application relies on DNS and reconnects after failover. Automated backups retain seven days. Deletion protection and a final snapshot with copied tags are configured. Confirm recovery times by restoring a backup in an approved environment.

**MySQL TLS.** The runtime downloads the Singapore RDS CA bundle over HTTPS. The entrypoint checks a specific mysqli initializer assignment in class-wpdb.php and replaces it with the [verified factory](../../modules/compute/runtime/common.php). It configures mysqlnd, the CA and server certificate verification before connection using the RDS DNS hostname. A generic SSL flag alone would not establish identity. The dedicated SQL account must require SSL during administrative setup. The source modification is version-sensitive and changes upstream checksums. Retest the connection, reconnect and invalid CA and hostname cases on every upgrade.

**EFS.** The [storage module](../../modules/storage/main.tf) encrypts Regional EFS at rest. Two mount targets permit NFS over TLS with IAM, noresvport and the designated access point. The access point enforces UID/GID 33 and creates /wp-content with mode 0750. Only this directory is bound to /var/www/html/wp-content. The service checks the NFSv4 mount repeatedly and does not intentionally fall back to local content.

A host lock waits up to 120 seconds. The [seed helper](../../modules/compute/runtime/seed.sh) stages missing files on the same filesystem, links complete copies, checks SHA-256 and publishes a marker by rename. Conflicts prevent readiness. Retries can fill partial directories while preserving uploads. A valid marker skips seeding, so it cannot detect subsequent corruption. Validate locking and interrupted writes on EFS. Define a separate content backup and restore procedure before relying on the site for recovery.

## Network controls

[Security groups](../../modules/security/main.tf) are stateful. Each row lists allowed new connections. Replies use connection tracking. No group admits SSH.

| Group | Inbound TCP | Outbound TCP |
|---|---|---|
| alb | 443 from com.amazonaws.global.cloudfront.origin-facing | 80 to ec2 |
| ec2 | 80 from alb, including probes | 3306 to rds, 2049 to efs, 443 to 0.0.0.0/0 |
| rds | 3306 from ec2 | No initiated outbound connections allowed by the group |
| efs | 2049 from ec2 | No initiated outbound connections allowed by the group |

The origin-facing prefix list consumes 55 of the default 60 inbound rule units. Confirm quotas. EC2 HTTPS egress limits ports but cannot distinguish destination domains. A single public ACL serves both the ALB and NAT.

[Custom subnet ACLs](../../modules/network/acl.tf) are stateless. All rules below allow TCP destination ports. Each named tier means both of its CIDRs. **Any** means 0.0.0.0/0 and **return** means 1024–65535. Unmatched traffic is denied.

| ACL | Inbound sources and ports | Outbound destinations and ports | Rules |
|---|---|---|---:|
| Public | Any 443 and return | Application 80, any 443 and return | 6 |
| Application | Public 80, application 2049, any return | Any 443, database 3306, application 2049, public and application return | 14 |
| Database | Application 3306 | Application return | 4 |

The 24 rules allow ALB health checks and responses, NAT HTTPS traffic, MySQL replies and cross-subnet NFS. Return ranges also include some service ports. The stateful groups therefore remain essential for peer restrictions. ACLs cannot identify established flows.

## IAM and credential boundaries

- The [instance role](../../modules/security/iam.tf) trusts EC2 and uses AmazonSSMManagedInstanceCore for management without a public shell. Review its Parameter Store read scope and restrict operator access to sessions.
- [Root](../../main.tf) attaches two separate GetSecretValue policies, one for the exact WordPress login ARN and one for the exact authentication seed ARN. RDS manages the master secret separately. No application policy grants access to it. A temporary, separately authorised private administrative path is required to create the database login.
- Terraform uses ephemeral random generation and write-only secret versions for the 40-character password and 80-character shared seed. The host retrieves both into protected files under /run, mode 0440, mounted read-only. HMAC-SHA512 derives eight consistently named WordPress keys and salts. Coordinate password changes with SQL grants and seed rotation with session invalidation. Neither secret is an output.
- The EFS policy grants the application role mount and write access through the mount target and designated access point. It denies root, missing or false secure transport and missing or mismatched access points. Audit other identity grants and control security group and role assignment. A role-specific allow cannot by itself exclude every unrelated IAM grant.
- The origin token is a separate sensitive input shared between CloudFront and ALB. Its validation excludes wildcard characters. The value can persist in state and plans. Restrict state access, never publish raw output, and coordinate rotation across both endpoints.

## Operational limits

The two CPU alarms and ALB probes cover scaling and target health. Before service use, review HTTP errors, latency, CPU credits, database capacity, EFS availability and service restarts. PHP emits fixed diagnostic categories to limit disclosure. Both zones share one NAT gateway. An outage in its zone can interrupt SSM, downloads and secret retrieval. The [deployment guide](deployment-guide.md) covers release checks, cost drivers and retirement controls.
