# Configuration and deployment prerequisites

The reference run stopped at planning. No live deployment or teardown has been tested.

## 1. Local checks

Follow the [local checks](../../README.md#run-the-local-checks) from a Git checkout. The Python helper validates the test inventory, renders a synthetic template and exercises the file publisher in a temporary directory. The two Terraform suites mock AWS and use plan mode. PHP lint requires a local CLI. Check the patched database class again inside the selected WordPress image before release.

## 2. Supply configuration

Start from [terraform.tfvars.example](../../terraform.tfvars.example). It is a template and Terraform does not automatically load this filename. Keep actual inputs in an ignored file such as evidence/plan-inputs.tfvars.json using Terraform JSON syntax with mode 0600 under a 0700 directory. Use a protected secret handler. Do not place secret values in commands, Git, console transcripts or the example.

| Input | Recorded plan | Future operational requirement |
|---|---|---|
| origin_hostname | origin.example.org, illustrative | Owned lowercase DNS hostname without scheme or port |
| certificate_arn | Illustrative, syntactically valid Singapore ARN | Issued, publicly trusted ACM certificate in ap-southeast-1 covering the origin hostname |
| origin_token | Disposable random value | Independent 32–100 character unpadded base64url value, no wildcards. Generate securely and coordinate rotation across the distribution and listener |
| application_enabled | true for the complete plan | false during first-stage setup, then true after prerequisites |
| Other defaults | Singapore, two zones, six /24 networks, t3.micro, db.t4g.micro, MySQL 8.4 and 20 GiB gp3 | Verify zone availability, class compatibility, schema name, quotas and sizing before use |

See [every input and output](module-reference.md). The project uses local state. Protect the working filesystem and state backups. The origin token can persist even when marked sensitive. The application password and shared seed use ephemeral generation with write-only secret versions.

## 3. Reproduce the real-provider plan

Use the [real-provider procedure](../real-provider-plan.md) for the API permissions, named profile, private JSON inputs, capture command, exit codes and sanitisation steps. The [recorded result](../evidence/plan-summary.md) is a first-creation plan. If a working directory already contains state, stop and review its ownership and refresh permissions. Never discard state to reproduce the recorded resource count.

## 4. Hypothetical staged activation

1. **Prepare dependencies.** Obtain the certificate and domain externally. Confirm HTTPS-only package, image and trust-store access, CloudFront prefix-list quota, available AZs, supported DB configuration and private administrative access. Review the resolved AMI and official WordPress image digest. Verify the release-specific mysqli change and UID/GID 33.
2. **Stage without capacity.** First review the configuration with application_enabled=false. This retains the ALB, distribution, data tier and launch template but omits the group, scaling policies and alarms. Expect unavailable targets until activation. Point the owned origin CNAME or alias at alb_dns_name. Confirm the chain and name match. Keep cloudfront_domain as the public WordPress host. The default CloudFront certificate covers that viewer hostname.
3. **Create the private login.** A separately approved, temporary SSM-managed administration context in an application subnet needs narrowly scoped MySQL connectivity and short-lived access to both database credentials. No such host or temporary rule is created here. The existing RDS group permits only the application group. Use a distinct temporary administrative group and reviewed access change. Keep master privileges off application instances. Retrieve secrets in memory without logging, use the RDS hostname and verified CA, and serialize setup under a database lock.
4. **Reconcile grants.** Verify the intended schema. Create or reconcile wordpress_app for both application source ranges using the current application password and REQUIRE SSL. Limit schema grants to SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, DROP and INDEX as required. No global privileges or grant option. Check the matched account, cipher and grants. Release the lock and revoke master access. Do not rotate credentials on retries.
5. **Install privately.** Use a separate unprivileged CLI context with the same WordPress release, mysqlnd trust configuration and dedicated login. Use a private CLI config without the web proxy guard. Never remove that guard on the deployed site. Check `wp core is-installed`. Distinguish connectivity errors from an empty database. Stop on unexpected partial tables. For an empty schema use a controlled WP-CLI installation with the wp_ prefix, a bundled theme, the HTTPS distribution URL and a protected password prompt. For an existing site verify rather than reinstall. Confirm persisted home and siteurl exactly match the HTTPS viewer URL without a trailing slash. Verify the administrator and theme. Remove temporary access and files.
6. **Activate.** Review a fresh plan with application_enabled=true. Confirm the ASG and both scaling rules return. After activation, require two healthy targets, valid sessions across instances, shared uploads and verified origin denial before opening traffic. Run the [acceptance cases](test-plan-and-results.md). Changing the flag back to false removes the ASG and scaling resources. Use this flag only for deliberate capacity changes.

## 5. Operation, cost and retirement

Monitor target health and service restarts as well as group CPU. Investigate TLS, mount, DNS or credential failures before allowing repeated replacements. Coordinate database password updates with the SQL account, shared seed changes with session invalidation and image updates with shared theme/plugin migrations. New templates do not roll existing instances automatically.

Budget for baseline EC2 and EBS, burst credits, the ALB and capacity units, NAT hours and processed data, public IPv4 addresses, cross-zone transfer, Multi-AZ RDS and backups, EFS storage and throughput, secrets, CloudFront delivery, alarms and retained snapshots. Staging still leaves chargeable infrastructure. No live bill was measured.

For hypothetical retirement, obtain separate approval, stop new writes, preserve and test database and EFS backups, drain traffic and review DNS and distribution dependencies. Check RDS deletion protection and the generated final snapshot name for collisions. Confirm retention decisions before changing any safeguard. The two managed application secrets have 30-day recovery windows. Account for retained snapshots, independent DNS and certificates, state backups and any outstanding costs. Verify inventory and revoke temporary access after retirement. No retirement action was executed.
