# requirements

Provider-free control evaluation shared by the root and workspace modules. It takes a catalog of controls with their mechanism (`native`, `terraform`, `external`, `unsupported`), the required set, attestations and exceptions, and returns a report and a list of violations.

The module does not fail on its own. Callers attach `length(violations) == 0` to a precondition so that the plan fails closed. This keeps the evaluation testable without a provider.

Rules:

- `native` or `terraform` and configured: `enforced`.
- `external` with an `external_controls` entry: `attested_external`.
- An active exception: `accepted_exception`. Exceptions must expire within `max_exception_days`.
- Unknown requirement keys, expired exceptions and exceptions beyond the horizon are violations.
- An attestation never satisfies an `unsupported` requirement.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.11.0 |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| catalog | Controls this scope can evaluate. `mechanism` is `native` (Anthropic enforces it once configured), `terraform` (plan-time validation), `external` (enforced outside this module) or `unsupported` (no mechanism exists). `satisfied` is true when this configuration enables the control. `fix` names the input that configures it. | ```map(object({ mechanism = string satisfied = bool detail = string fix = optional(string) }))``` | n/a | yes |
| required | Requirement keys this scope must meet. | `set(string)` | n/a | yes |
| scope | Label used in violation messages, such as `workspace payments-prod` or `organization`. | `string` | n/a | yes |
| attestation_input | Address of the caller's attestation input, used in violation messages. | `string` | `"external_controls"` | no |
| exception_input | Address of the caller's exception input, used in violation messages. | `string` | `"exceptions"` | no |
| exception_warning_days | Exceptions that expire within this many days of the plan time are listed in `expiring_exceptions`. | `number` | `30` | no |
| exceptions | Time-boxed risk acceptances, keyed by requirement. `expires_on` is a date in YYYY-MM-DD format. | ```map(object({ owner = string reason = string expires_on = string }))``` | `{}` | no |
| external_controls | Attestations for requirements enforced outside Terraform, keyed by requirement. `reference` points to the evidence (runbook, ticket, console URL, policy ID). | ```map(object({ owner = string reference = string }))``` | `{}` | no |
| max_exception_days | Longest allowed exception horizon, in days from the plan time. | `number` | `180` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| expiring_exceptions | Active exceptions that expire within `exception_warning_days`, keyed by requirement, with owner and expires_on. |
| report | Per-requirement result: status (`enforced`, `attested_external`, `accepted_exception`, `violation`), mechanism, detail, owner, reference and expires_on. |
| violations | Human-readable violations. An empty list means every requirement is enforced, attested or excepted. |
<!-- END_TF_DOCS -->
