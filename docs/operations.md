# Operations

## State and credentials

State holds the workspace layout, tags, membership by user ID, service accounts, federation issuers and rules, and telemetry endpoints. It holds no secrets when telemetry headers come through the ephemeral `telemetry_headers` variable.

- Use an encrypted remote backend with locking, and grant state read only to the pipeline that applies it.
- Saved plans and CI plan logs contain the same values as state.
- Write-only arguments (`headers_wo`, `secret_value_wo`) must come from variables declared `ephemeral = true`.
- With an organization credential, run only modules you have reviewed: any provisioner or provider in the run can read it.

| State | Credential | Contents |
| --- | --- | --- |
| Organization | Federation profile from the Console-created `org:admin` rule. | Root module. |
| One per workspace or team | Federation profile from a `workspace:developer` rule created by this module. | `modules/agent-environment`, agents, vault credentials. |

For GitHub Actions, match the federation rule on `repository_id` and `repository_owner_id`, plus the GitHub environment or `ref` with `event_name = push`. `pull_request_target`, `issue_comment` and `workflow_run` runs carry the default branch ref but act for other people. Setup: [Run Terraform from a pipeline](https://platform.claude.com/docs/en/cli-sdks-libraries/sdks/terraform/authentication#run-terraform-from-a-pipeline).

## Drift detection

Run on a schedule, in the pipeline that owns the state:

```bash
terraform plan -detailed-exitcode -lock=false
terraform plan -refresh-only -detailed-exitcode -lock=false
```

- Exit code 2 from the first command: a managed role, cap, tag or rule changed in the Console.
- Only the second command shows a federation rule enabled in an extra workspace outside Terraform.
- Developer API keys, organization admins and Console-only federation rules are not in state. Inventory them through the Admin API.

## Change safety

| Change | What happens | Procedure |
| --- | --- | --- |
| Remove a workspace | Plan fails while deletion protection is on. | Set `deletion_protection = false`, apply, then remove the entry. Archival is permanent. |
| Rename a workspace | In-place update. | Change `name`, keep the map key. |
| Rename a map key | Destroy and create. | Add a `moved` block between the two `module.workspace[...]` addresses. |
| Rename a service account | The old account is archived, then the new one is created. | Disable deletion protection first; update the workload with the new rule ID. |
| Change spend limit `period` | Replacement. | See [Spend limit replacement](#spend-limit-replacement). |
| Change `external_key_id` or `user_profile_id` after set | Plan fails. | Create a new workspace and migrate. |
| Remove `compliance_api` | The Compliance API keeps its last state. | Set `disabled` and apply first. |
| Stop managing a resource | - | `removed { from = ... lifecycle { destroy = false } }`. |

## Spend limit replacement

The spend limit API is an upsert keyed on scope and period. Destroying the resource deletes the live limit, including one first set in the Console. This section follows the provider documentation and source, not a live test.

- Changing the amount updates the limit in place.
- Changing `period` deletes the old limit, then creates the new one. If the create fails, apply again and confirm the limit in the Console.
- Do not add `create_before_destroy`: on a forced replacement the new instance takes over the existing limit and the old instance's delete removes it.
- Setting `spend_limit = null` or turning `spend_limit_api_enabled` off deletes the live limit. To hand a cap back to the Console, use a `removed` block with `destroy = false` in the same change and attest the cap in `external_controls`.
- `organization_spend_limit.is_enabled = false` in the outputs means extra usage is off and the cap is stored but not applied.

## Importing an existing organization

1. Declare existing workspaces in `workspaces` with their current names and settings.
2. Add `import` blocks:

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

3. Review the plan. Expect tag additions (`managed_by`, `governance_profile`, ownership tags).
4. The first apply takes over an existing spend limit with the same scope and period and sets its amount.

## Recovering from a failed apply

The provider does not retry most creates after a server error or a dropped connection. Check whether the object exists and import it before applying again. Service account and issuer names are organization-unique, so a repeated create fails with HTTP 409 instead of duplicating the object.

## Rotating telemetry headers

1. Update the secret that feeds `telemetry_headers`.
2. Increment `headers_wo_version` on the destination and apply.

Changing the scheme, host or port of `endpoint_url` without incrementing `headers_wo_version` in the same apply removes all headers from the destination. The module does not detect this.

## Retiring idle workspaces and credentials

1. Confirm no usage over the trailing 90 days in the Usage and Cost Analytics API.
2. Search secret stores and CI configuration for references.
3. Ask the recorded `owner`.
4. Disable first: set the API key inactive, or remove federation from the service account. Archive after a quarantine period with no usage.
