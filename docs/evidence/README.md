# Validation evidence

Recorded with Terraform 1.17.3 and hashicorp/aws 6.75.0. The text transcripts retain their original test paths and labels.

| File | Evidence |
| --- | --- |
| [format.txt](format.txt) | CLI and provider versions, formatting changes and final check status |
| [validate.txt](validate.txt) | Static configuration validation |
| [tests.txt](tests.txt) | Complete default-verbosity mocked test output |
| [local.txt](local.txt) | Test inventory, provider-free render, Bash parsing, static security checks, local seed fixtures, PHP availability and Git exclusions |
| [plan-summary.md](plan-summary.md) | Resource counts, redactions and deferred reads |
| [terraform-plan.txt](terraform-plan.txt) | Sanitised real-provider plan with 87 additions, zero changes and zero destructions |

See the [local checks](../../README.md#run-the-local-checks), [test coverage](../reference/test-plan-and-results.md) and [planning guide](../real-provider-plan.md). The local fixtures exercise file operations only. No deployment, container execution or EFS connectivity was tested. PHP lint is pending.

Keep private inputs and unreviewed output in the ignored root `evidence/` directory. Only publish reviewed, sanitised transcripts here.
