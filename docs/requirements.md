# Project requirements

The design targets replaceable WordPress instances across two Availability Zones in Singapore. The [test record](reference/test-plan-and-results.md) separates configuration checks from live acceptance tests.

| Objective | Design constraint | Verification still needed |
|---|---|---|
| Secure delivery | CloudFront redirects to HTTPS, uses TLS to the ALB and caches only two public files. The listener requires the shared header. | Certificate trust, origin denial, cookie isolation and login redirects |
| Replaceable application hosts | Private EC2 instances run a versioned WordPress image with IMDSv2, encrypted volumes and ALB readiness checks. | Image startup, PHP lint, reboot and target replacement |
| Capacity | Start with two instances, keep one to four. Add one above 80% group CPU or remove one below 40% for six consecutive five-minute periods. | Load response, cooldown, equality and capacity limits |
| Durable state | Private encrypted Multi-AZ RDS MySQL stores relational data. Regional EFS shares wp-content over TLS. | Writer failover, recovery, concurrent storage access and TLS rejection |
| Restricted access | Separate security groups and subnet ACLs limit paths. The instance role reads two application secrets and uses Systems Manager. | Effective permissions, management access and network isolation |
| Reproducibility | Six modules, a locked provider, example inputs, plan-only tests and sanitised plan evidence | Confirm AMI and image digest before release |

[Architecture and security](reference/architecture-and-security.md) · [Module interfaces](reference/module-reference.md) · [Plan summary](evidence/plan-summary.md)
