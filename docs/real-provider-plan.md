# Planning with the AWS provider

The [recorded plan](evidence/plan-summary.md) used an authenticated session in ap-southeast-1. Local tests use mocked AWS responses. To reproduce the authenticated check, use a short-lived session for an account where you have permission to plan.

## Scope and identity

Use the supplied lock file. The recorded first-creation plan used the default workspace with no prior state. Check workspace selection, automatically loaded variables and any Terraform CLI overrides before planning. Never discard existing state to reproduce the recorded counts.

The following API calls depend on provider initialization and deferred reads. The planning identity was not independently tested for minimum privileges.

| Caller or lookup | Access | Scope and timing |
|---|---|---|
| AWS provider identity | [STS GetCallerIdentity](https://docs.aws.amazon.com/STS/latest/APIReference/API_GetCallerIdentity.html) | Requires valid signed requests and reachable STS. No explicit IAM allow required. Any role assumption requires separately approved trust and authentication permissions |
| security.data.aws_ec2_managed_prefix_list.cloudfront | ec2:DescribeManagedPrefixLists and ec2:GetManagedPrefixListEntries | Resolve com.amazonaws.global.cloudfront.origin-facing in Singapore. Describe requires list visibility. Scope entry reads to the managed list where supported. [Provider lookup](https://github.com/hashicorp/terraform-provider-aws/blob/v6.75.0/internal/service/ec2/vpc_managed_prefix_list_data_source.go) |
| compute.data.aws_ssm_parameter.al2023 | ssm:GetParameter | Only /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 in Singapore. Public string, decryption disabled. [Provider lookup](https://github.com/hashicorp/terraform-provider-aws/blob/v6.75.0/internal/service/ssm/parameter_data_source.go) |
| Root authentication seed and database application password | secretsmanager:GetRandomPassword | Both [ephemeral generators](https://github.com/hashicorp/terraform-provider-aws/blob/v6.75.0/internal/service/secretsmanager/random_password_ephemeral.go) can request random material during planning. This non-persistent API needs resource * because no existing secret is addressed. No secret reads or writes required for these generators |

The two data sources are the only explicit AWS data blocks. [Module dependencies](https://developer.hashicorp.com/terraform/language/meta-arguments/depends_on) can defer reads, particularly the AMI lookup, leaving values unknown. No ACM, DNS or AMI compatibility lookup verifies the supplied configuration. An existing state would require separate refresh permissions for managed resources across EC2, IAM, ELB, Auto Scaling, CloudWatch, CloudFront, EFS, RDS and Secrets Manager. Stop for scoped review in that case. Do not grant broad write access, iam:PassRole or application/master credential reads to obtain a first-creation plan.

## Inputs and limits

The [example configuration](../terraform.tfvars.example) uses illustrative origin DNS and certificate identifiers. The provider does not look up the certificate or resolve the hostname during planning. A successful plan cannot establish trust, ownership, regional availability or service quotas. See the [deployment prerequisites](reference/deployment-guide.md) for the staging sequence.

Supply the required `origin_hostname`, `certificate_arn` and a private `origin_token` of 32–100 unpadded base64url characters. Use a disposable random token for illustration. Keep `application_enabled=true` for the complete graph. The recorded plan resolved the CloudFront prefix list and opened both ephemeral password generators. The AMI lookup was deferred.

## Private capture

1. Review [the local checks](../README.md), lock file and AWS session permissions. Keep provider tracing, shell tracing and terminal recording disabled. Use an isolated local session with no shared logs. Prepare the reviewed inputs at evidence/plan-inputs.tfvars.json with owner-only access. Use a new private output filename for each run.
2. Only after explicit approval, run from the root in a shell that preserves the exit status. The following example avoids a binary plan and refuses to overwrite an existing transcript.

```sh
(
  umask 077
  set -C
  AWS_PROFILE="${APPROVED_PROFILE:?Explicit named profile required}" AWS_REGION=ap-southeast-1 \
    AWS_EC2_METADATA_DISABLED=true CHECKPOINT_DISABLE=1 \
    terraform plan -input=false -no-color -detailed-exitcode \
    -var-file=evidence/plan-inputs.tfvars.json >evidence/plan-private.txt 2>&1
)
```

3. Record the [Terraform exit status](https://developer.hashicorp.com/terraform/cli/commands/plan) immediately. Code 2 means a successful diff, 0 means no changes and 1 means failure. Expect additions for an empty initial state. Investigate an empty diff, unexpected removals, failed API calls or any missing module. Never try to resolve an error by provisioning or bypassing provider checks.
4. Inspect the private text locally. Prepare a separate reviewed copy preserving resource addresses, change actions, safe configuration, unknown values and summary counts. Redact account identifiers, ARNs where sensitive, hostnames, tokens, custom header values, listener conditions, user data, addresses, secret payloads, session details and diagnostic context. Review multiline and encoded fields. Never rely on sensitive marking alone. Do not share state, binary or JSON plans, raw output or inputs.
5. Recheck the copy for secrets and confirm redactions with an independent reviewer. Record time, versions, input assumptions, status, pending reads and limitations before publishing the reviewed copy. Keep originals private under the agreed retention policy.
