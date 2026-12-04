# Operations

## State and plan security

State for the root module holds the workspace layout, tags, workspace membership by user ID, service accounts, federation issuers and rules, telemetry endpoint URLs and header names, and the governance report. It holds no secrets when telemetry headers come through the ephemeral `telemetry_headers` variable.

- Use a remote backend with encryption at rest under a customer-managed key, versioning, locking and access logs: S3 with SSE-KMS and DynamoDB or S3 native locking, GCS with CMEK, Azure Storage with CMEK, or HCP Terraform.
- Grant state read only to the pipeline that applies it and to break-glass roles.
- Treat saved plans and CI plan logs as sensitive; they contain the same values as state.
- Never pass secrets through ordinary variables or `.tfvars`. Write-only arguments (`headers_wo`, `secret_value_wo`) must come from variables declared `ephemeral = true`; otherwise the value lands in saved plans.
- Commit `.terraform.lock.hcl` in every root configuration and review provider upgrades as code changes.
- With an organization-level credential, run only modules you have reviewed. Provisioners, `external` data sources and other providers can read the Anthropic credential from the environment and `~/.config/anthropic`.

## Pipeline layout

| State | Credential | Contents |
| --- | --- | --- |
| `anthropic-organization` | Federation profile from a Console-created `org:admin` rule, service account with organization role `admin`. | Root module. |
| One per product workspace, or per team | Federation profile from a `workspace:developer` rule created by this module. | `modules/agent-environment`, agents, skills, vault credentials. |

Gate production applies on a reviewed plan. A minimal GitHub Actions job for the organization state:

```yaml
permissions:
  id-token: write
  contents: read
```

Configure the federation profile as described in [Run Terraform from a pipeline](https://platform.claude.com/docs/en/cli-sdks-libraries/sdks/terraform/authentication#run-terraform-from-a-pipeline). Match the federation rule on immutable claims (`repository_id`, `repository_owner_id`) and on the GitHub environment or `ref` plus `event_name = push`. `pull_request_target`, `issue_comment` and `workflow_run` runs also carry the default branch ref but run on behalf of other people.

## Drift detection

Run on a schedule, in the pipeline that owns the state:

```bash
terraform plan -detailed-exitcode -lock=false
terraform plan -refresh-only -detailed-exitcode -lock=false
```

- Exit code 2 from the first command means configuration and live state differ: a Console change to a managed role, cap, tag or rule.
- The second command is the only way to see a federation rule enabled in an extra workspace outside Terraform, and only until the next apply records it.
- `audit_rate_limits = true` puts workspace rate limits and their source (`workspace` or `organization`) in the `rate_limits` output for comparison between runs.

Resources this module does not manage, such as Developer API keys, organization admins and Console-only federation rules, are invisible to drift detection. Inventory them through the Admin API on the same schedule (`admin_access_review`, `api_key_lifecycle`).

## Change safety

| Change | What happens | Procedure |
| --- | --- | --- |
| Remove a workspace from `workspaces` | Plan fails while deletion protection is on. | Set `deletion_protection = false` for that workspace, apply, then remove the entry and apply. Destroy archives the workspace and its Developer API keys permanently. |
| Rename a workspace | In-place update when only `name` changes; the map key stays. | Change `name`, keep the key. |
| Rename a map key | Terraform plans destroy and create. | Add a `moved` block from `module.anthropic_governance.module.workspace["old"]` to `["new"]`. |
| Rename a service account | Replacement: the old account is archived, then the new one is created. Archival is permanent. | Disable deletion protection for the workspace and apply. Rename and apply. Re-enable protection. Update the workload's federation profile with the new rule ID if the rule was replaced. |
| Change spend limit `period` | Replacement of the limit. | See [Spend limit replacement](#spend-limit-replacement). |
| Change `external_key_id` or `user_profile_id` after set | Plan fails. | Create a new workspace and migrate. |
| Remove `compliance_api` | Resource leaves state; the Compliance API stays in its last state. | Set `disabled` and apply first if the intent is to turn it off. |
| Stop managing a resource without destroying it | - | `removed { from = ... lifecycle { destroy = false } }`. |

## Importing an existing organization

1. List existing workspaces, service accounts, issuers and rules (Console or Admin API).
2. Declare them in `workspaces` with their current names and settings.
3. Add `import` blocks, for example:

   ```hcl
   import {
     to = module.anthropic_governance.module.workspace["support-bot-prod"].anthropic_workspace.this
     id = "wrkspc_01..."
   }

   import {
     to = module.anthropic_governance.module.workspace["support-bot-prod"].anthropic_workspace_member.this["user_01..."]
     id = "wrkspc_01.../user_01..."
   }
   ```

4. Review the plan until it shows only intended changes. Expect tag additions (`managed_by`, `governance_profile`, ownership tags).
5. An existing spend limit for the same scope and period is taken over by the first apply, which sets its amount.

## Spend limit replacement

The spend limit API is an upsert keyed on scope and period, and destroying the resource deletes the live limit, including one first set in the Console.

- Changing `amount_minor_units` updates the limit in place.
- Changing `period` replaces it: Terraform deletes the old limit, then creates the new one. If the create fails, no cap exists; apply again at once and confirm the limit in the Console.
- Do not wrap these resources in `create_before_destroy` and do not run a forced replacement with it: the new instance takes over the existing limit and the old instance's delete then removes it.
- Setting `spend_limit = null`, or turning `spend_limit_api_enabled` off, destroys the resource and deletes the live limit. To hand a cap back to the Console without deleting it, add `removed { from = ... lifecycle { destroy = false } }` for the spend limit address in the same change, then attest the cap in `external_controls`.
- After each apply, read the `organization_spend_limit` output: `is_enabled = false` means extra usage is switched off for the organization and the cap is stored but not applied.

This section follows the provider documentation and source; it was not exercised against the live API.

## Recovering from a failed apply

The provider does not retry most creates after a server error or a dropped connection, to avoid duplicates. After an interrupted apply, check whether the object exists in the Console or through the Admin API and import it before applying again. Service account and issuer names are organization-unique, so a retried create of an orphaned object fails with HTTP 409 rather than duplicating it.

## Rotating telemetry headers

1. Update the secret in the secret store that feeds `telemetry_headers`.
2. Increment `headers_wo_version` on the destination and apply.
3. Changing the scheme, host or port of `endpoint_url` without changing `headers_wo_version` in the same apply removes all headers from the destination. The module does not detect this case.

Each `telemetry_headers` key must name a destination that sets `headers_wo_version`; the module rejects other keys at plan time.

## Idle units

Retiring a workspace, key or service account is a reviewed change, not an automated sweep:

1. Confirm zero usage over the trailing 90 days in the Usage and Cost Analytics API, grouped by workspace, API key or actor.
2. Search secret stores, CI environments and repository configuration for references; a referenced credential is in use regardless of spend.
3. Ask the recorded `owner`.
4. Disable first: set a Developer API key to `inactive` through the Admin API, or remove federation from a service account. Delete or archive only after a quarantine period with no usage and no error reports.
