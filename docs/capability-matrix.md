# Provider capability matrix

Checked against `anthropics/anthropic` 0.1.0 (public beta, released 2026-12-03) on 2026-12-04, from the provider schemas and source and the Claude Platform documentation. Nothing was exercised against a live organization. Re-verify on every provider upgrade ([UPGRADING.md](../UPGRADING.md)).

Sources: [provider repository](https://github.com/anthropics/terraform-provider-anthropic), [provider behavior](https://platform.claude.com/docs/en/cli-sdks-libraries/sdks/terraform/behavior), [provider authentication](https://platform.claude.com/docs/en/cli-sdks-libraries/sdks/terraform/authentication), [Workspaces](https://platform.claude.com/docs/en/manage-claude/workspaces), [WIF Admin API](https://platform.claude.com/docs/en/manage-claude/wif-admin-api), [Data residency](https://platform.claude.com/docs/en/manage-claude/data-residency), [API keys](https://platform.claude.com/docs/en/manage-claude/api-keys), [Rate Limits API](https://platform.claude.com/docs/en/manage-claude/rate-limits-api), [Spend Limits API](https://platform.claude.com/docs/en/manage-claude/spend-limits-api), [Usage and Cost Analytics API](https://platform.claude.com/docs/en/manage-claude/usage-cost-analytics-api), [Compliance API](https://platform.claude.com/docs/en/manage-claude/compliance-api), [OpenTelemetry](https://platform.claude.com/docs/en/manage-claude/opentelemetry).

## Mechanisms

| Mechanism | Meaning | What the module does |
| --- | --- | --- |
| `native` | Anthropic enforces it once configured. | Configures it; fails the plan when required and not configured. |
| `terraform` | Plan-time validation. A Console change is not blocked. | Validates input. |
| `external` | No provider resource. Another system enforces it. | Requires an `external_controls` entry with owner and evidence reference. |
| `unsupported` | No mechanism exists. | Fails the plan unless a time-boxed exception is recorded. An attestation does not satisfy it. |

`governance_report` statuses: `enforced`, `attested_external`, `accepted_exception`. The module cannot verify an attestation.

## Requirement catalog

The `requirement_catalog` output returns the same keys with their mechanism, and whether each scope requires and satisfies them.

### Workspace scope

| Requirement | Mechanism | Satisfied when | Profiles |
| --- | --- | --- | --- |
| `ownership_tags` | terraform | Always; `ownership` is a required input. | all |
| `member_least_privilege` | terraform | Declared members and service accounts are within the profile limits. | all |
| `spend_cap` | native with `spend_limit_api_enabled`, otherwise external | `spend_limit` set, or an attestation. | all |
| `inference_geo_restricted` | native | `allowed_inference_geos` contains neither `unrestricted` nor `global`. | strict |
| `workload_identity_federation` | terraform | Every declared service account has `federation`. | strict |
| `spend_alerts` | external | Attestation. | strict |
| `cmek` | native | `external_key_id` set. | opt-in |
| `customer_user_profile` | native | `user_profile_id` set. | opt-in |
| `rate_limit_isolation` | external | Attestation. | opt-in |
| `api_key_lifecycle` | external | Attestation. | opt-in |
| `zero_data_retention` | external | Attestation. | opt-in |
| `eu_data_residency` | unsupported | Never. | opt-in |

### Organization scope

| Requirement | Mechanism | Satisfied when | Default |
| --- | --- | --- | --- |
| `org_spend_cap` | native with `spend_limit_api_enabled`, otherwise external | `organization_spend_limit` set, or an attestation. | always required |
| `audit_log_api` | native | `compliance_api = "enabled"`. | opt-in |
| `telemetry_export` | native | Every declared workspace is covered by an enabled destination. | opt-in |
| `admin_access_review` | external | Attestation. | opt-in |
| `sso_enforcement` | external | Attestation. | opt-in |

Checks read configuration, not live state. They do not see members, keys or service accounts created outside Terraform, a destination the API disabled after delivery failures, or a cap that is stored but not applied because extra usage is off (`organization_spend_limit.is_enabled` output).

## Provider resources used

| Resource | Used by | Behavior that shapes the design |
| --- | --- | --- |
| `anthropic_workspace` | `modules/workspace` | Destroy archives the workspace and its Developer API keys permanently. `external_key_id` and `user_profile_id` are write-once. `workspace_geo` accepts only `us`. Tag keys must not start with `anthropic`. |
| `anthropic_workspace_member` | `modules/workspace` | Keyed by user ID. Organization admins and billing members cannot be added. `workspace_restricted_developer` differs from `workspace_developer` only in the Console; through the API the access is the same. |
| `anthropic_service_account` | `modules/workspace` | Needs an `org:admin` token; Admin API keys are refused. A federated token cannot set `organization_role = admin`. Names are organization-unique and a name change replaces the account. |
| `anthropic_workspace_service_account` | `modules/workspace` | Every service account keeps an implicit membership in the default workspace. |
| `anthropic_federation_issuer` | root | The module always sets `check_jti = true`. The API refuses updates to an issuer that backs an `org:admin` rule. |
| `anthropic_federation_rule` | `modules/workspace` | The API accepts only `workspace:developer` and `workspace:inference`. `applies_to_all_workspaces` also covers future workspaces; the module always sets it to false. |
| `anthropic_compliance_settings` | root | Destroy removes it from state without disabling the Compliance API. |
| `anthropic_beta_spend_limit` | root, `modules/workspace` | Upsert keyed on scope and period, so apply takes over an existing limit and destroy deletes it. `amount` is a string in minor units. See the note below. |
| `anthropic_beta_telemetry_destination` | root | `headers_wo` is write-only. At most 100 workspace IDs per list. Under a HIPAA, FERPA or K-12 restriction, only metadata is exported. |
| `anthropic_beta_environment`, `anthropic_beta_vault` | `modules/agent-environment` | Networking is `limited` or `unrestricted`. Packages need `allow_package_managers`. |
| `anthropic_workspace_rate_limits` (data) | `modules/workspace` | Read-only; shows whether each limit is a workspace override or inherited. |

Spend limit availability: the two sources disagree. The Spend Limits API guide says the API serves Claude Enterprise organizations, `user` scope and `monthly` only. The provider schema, which is newer, says Console organizations set `organization` and `workspace` limits in early access and accepts `daily`, `weekly` and `monthly`, noting that not every organization can use every period. The module follows the provider schema, keeps the capability behind `spend_limit_api_enabled` and defaults to `monthly`.

The module does not use `anthropic_organization_users` or `anthropic_effective_spend_limits`: both write names and emails to state.

## Not available in provider 0.1.0

| Need | Where it lives today |
| --- | --- |
| Developer API keys | Created in the Console, where expiration is set once. The Admin API lists keys and can set them inactive. |
| Workspace rate-limit overrides | Rate Limits API or Console. A value above the organization limit is stored, but the lower one applies. |
| Spend alerts below a cap | Console email notifications per workspace, when Anthropic bills the organization directly, or a FinOps tool. |
| Usage and cost reports | Usage and Cost Analytics API, grouped by workspace, API key or actor. The module emits only the `cost_allocation` mapping. |
| Data residency outside the US | Not available: `workspace_geo` is `us`; inference geos are `us` and `global`. |
| Zero data retention | Enabled by Anthropic per organization. Managed Agents is not eligible. |
| Model allow-lists per workspace | Not exposed. |
| People: invites, organization roles, SSO | Console, Admin API, SCIM. |
