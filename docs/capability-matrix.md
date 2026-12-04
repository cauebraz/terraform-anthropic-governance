# Provider capability matrix

Verified against `anthropics/anthropic` 0.1.0 (released 2026-12-03, public beta) on 2026-12-04. Sources:

- Provider schemas: `docs/resources/*.md` and `docs/data-sources/*.md` in [anthropics/terraform-provider-anthropic](https://github.com/anthropics/terraform-provider-anthropic) at `main`.
- [How the Terraform provider behaves](https://platform.claude.com/docs/en/cli-sdks-libraries/sdks/terraform/behavior), [Authenticate the Terraform provider](https://platform.claude.com/docs/en/cli-sdks-libraries/sdks/terraform/authentication) and [Operations](https://platform.claude.com/docs/en/cli-sdks-libraries/sdks/terraform/operations).
- Platform guides: [Workspaces](https://platform.claude.com/docs/en/manage-claude/workspaces), [Manage WIF with the Admin API](https://platform.claude.com/docs/en/manage-claude/wif-admin-api), [WIF reference](https://platform.claude.com/docs/en/manage-claude/wif-reference), [Data residency](https://platform.claude.com/docs/en/manage-claude/data-residency), [Developer API keys](https://platform.claude.com/docs/en/manage-claude/api-keys), [Rate Limits API](https://platform.claude.com/docs/en/manage-claude/rate-limits-api), [Spend Limits API](https://platform.claude.com/docs/en/manage-claude/spend-limits-api), [Usage and Cost Analytics API](https://platform.claude.com/docs/en/manage-claude/usage-cost-analytics-api), [Compliance API](https://platform.claude.com/docs/en/manage-claude/compliance-api), [OpenTelemetry](https://platform.claude.com/docs/en/manage-claude/opentelemetry) and [API and data retention](https://platform.claude.com/docs/en/manage-claude/api-and-data-retention).

Nothing on this page was exercised against a live organization. Rows marked "not verified live" state what the documentation says, not what an apply showed.

Re-verify this page on every provider upgrade (see [UPGRADING.md](../UPGRADING.md)).

## How a control is enforced

Every requirement this module evaluates has exactly one mechanism. The governance report and the plan-time gate use the same vocabulary.

| Mechanism | Meaning | What the module does |
| --- | --- | --- |
| `native` | Anthropic enforces it at request time once configured. | Configures it. A required but unconfigured native control fails the plan. |
| `terraform` | Plan-time validation in this module. Nothing stops a change made in the Console. | Validates input. Drift detection catches out-of-band changes to managed resources only. |
| `external` | No provider resource exists. Another system (Console, Admin API, IdP, FinOps tool, contract) enforces it. | Requires an `external_controls` attestation with owner and evidence reference; otherwise fails the plan. |
| `unsupported` | No mechanism exists in the provider or the API. | Fails the plan unless a time-boxed exception (owner, reason, expiry within `max_exception_days`) is recorded. An attestation cannot satisfy it. |

Statuses in `governance_report`: `enforced`, `attested_external`, `accepted_exception`. A `violation` never reaches the report because the plan stops first.

An attestation records who claims a control exists. The module cannot verify it. Treat attestations as audit evidence that needs periodic review, not as proof of enforcement.

## Requirement catalog

### Workspace scope (`modules/workspace`)

| Requirement | Mechanism | Satisfied when | Profiles requiring it |
| --- | --- | --- | --- |
| `ownership_tags` | terraform | Always: `ownership` is a required, validated input written to workspace tags. | all |
| `member_least_privilege` | terraform | Admin count and service account roles are within profile limits; token lifetime and subject wildcard rules hold. Covers only the members and service accounts declared in this module. | all |
| `spend_cap` | native when `spend_limit_api_enabled`, otherwise external | `spend_limit` set (native), or an attestation (external). | all |
| `inference_geo_restricted` | native | `data_residency.allowed_inference_geos` set and containing neither `unrestricted` nor `global`. The only other geo today is `us`. | strict |
| `workload_identity_federation` | terraform | Every service account managed here has `federation`. API keys created outside Terraform are invisible to this check. | strict |
| `spend_alerts` | external | Attestation. No alert resource exists. The Console offers workspace email notifications at a chosen amount when Anthropic bills the organization directly. | strict |
| `cmek` | native | `external_key_id` set. | opt-in |
| `customer_user_profile` | native | `user_profile_id` set. | opt-in |
| `rate_limit_isolation` | external | Attestation. Workspace rate-limit overrides are read-only in the provider. | opt-in |
| `api_key_lifecycle` | external | Attestation. Developer API keys are not a provider resource. Expiration is chosen at creation in the Console and cannot change afterward; an organization can set a maximum expiration policy. | opt-in |
| `zero_data_retention` | external | Attestation. Anthropic enables a zero data retention arrangement per organization; no API or provider setting controls it. Claude Managed Agents is not eligible. | opt-in |
| `eu_data_residency` | unsupported | Never. `workspace_geo` accepts only `us`, and inference geos are only `us` and `global`. | opt-in |

### Organization scope (root module)

| Requirement | Mechanism | Satisfied when | Default |
| --- | --- | --- | --- |
| `org_spend_cap` | native when `spend_limit_api_enabled`, otherwise external | `organization_spend_limit` set, or an attestation. The check reads configuration: the cap is stored but not applied while extra usage is off for the organization (`organization_spend_limit.is_enabled` output). | required, cannot be removed |
| `audit_log_api` | native | `compliance_api = "enabled"`. This turns the Compliance API on; it does not prove that anyone reads the Activity Feed. | opt-in |
| `telemetry_export` | native | Every workspace declared in `workspaces` is covered by an enabled telemetry destination. The check reads configuration, not delivery: the API can disable a destination after sustained failure. | opt-in |
| `admin_access_review` | external | Attestation. Org admins, Admin API keys and `org:admin` federation rules are outside the module. | opt-in |
| `sso_enforcement` | external | Attestation. SSO and SCIM live in the Console and the IdP. | opt-in |

## Provider resources

Status: `GA` (no `beta_` prefix; the whole provider is still a public beta), `beta` (calls a beta API with a beta header), `early access` (requires enablement by Anthropic), `feature-gated` (API returns 404 until enabled), `Enterprise` (Claude Enterprise organizations and Enterprise Admin API key scopes).

| Resource | Status | Used by this module | Notes that shape the design |
| --- | --- | --- | --- |
| `anthropic_workspace` | GA | `modules/workspace` | An organization holds at most 1,000 workspaces by default (archived and default workspaces do not count). Destroy archives the workspace and its Developer API keys permanently. `deletion_protection` defaults to true and is read from state, so disabling it needs its own apply. `external_key_id` and `user_profile_id` are write-once. `workspace_geo` accepts only `us`. Tag keys must not start with `anthropic`. |
| `anthropic_workspace_member` | GA | `modules/workspace` | Keyed by user ID. Org admins and billing members cannot be added or removed. Role `workspace_billing` is rejected. `workspace_restricted_developer` (Workspace Limited Developer) differs from `workspace_developer` only in the Console interface; with an API key or login it has the same access, so it is not a security boundary. |
| `anthropic_service_account` | GA | `modules/workspace` | Needs an `org:admin` token (Admin API keys are refused). A federated token cannot set `organization_role = admin`, even on an account that already has it. Name change forces replacement. Names are organization-unique, so the module keeps Terraform's default order (archive, then create); a forced replacement with `create_before_destroy` would fail on the duplicate name. |
| `anthropic_workspace_service_account` | GA | `modules/workspace` | In the default workspace, destroy only resets the role to `workspace_user`; every service account keeps an implicit default-workspace membership. |
| `anthropic_federation_issuer` | GA | root | `check_jti` (replay protection) defaults to true; the module pins it to true. An OAuth caller cannot update an issuer that backs a rule with a scope other than `workspace:developer` or `workspace:inference`, so the issuer behind the Console-created `org:admin` bootstrap rule should be a dedicated one that this module does not manage. |
| `anthropic_federation_rule` | GA | `modules/workspace` | Through the API, `oauth_scope` can only be `workspace:developer` or `workspace:inference`. `org:admin` rules are Console-only. `applies_to_all_workspaces` also covers workspaces created later; the module always sets it to false. A rule enabled in an extra workspace outside Terraform does not show in a normal plan, only in `plan -refresh-only`. |
| `anthropic_federation_rule_workspace` | GA | no | The module binds each rule to exactly one workspace. Multi-workspace rules are a roadmap item. |
| `anthropic_external_key` | GA | no (consumer-managed) | Workspaces reference it through `external_key_id`. Attachment is one-way; `provider_config` becomes immutable once any workspace uses the key. Platform-specific attach flows (Claude API, Claude Platform on AWS, Google Cloud) do not fit one module interface. |
| `anthropic_compliance_settings` | GA | root | Destroy only removes it from state; it does not disable the Compliance API. |
| `anthropic_rbac_group`, `anthropic_rbac_group_member` | GA, Enterprise | no | Role attachment is read-only in the API. SCIM-sourced groups belong to the IdP. Roadmap. |
| `anthropic_skill` | GA | no | Application artifact, not governance. |
| `anthropic_beta_spend_limit` | beta; `organization` and `workspace` scopes are early access for Console organizations; `user` scope is for Claude Enterprise | root, `modules/workspace` | One limit per scope and period; the API call is an upsert, so apply takes over an existing limit. Changing `scope` or `period` replaces the resource. `amount` is a string in minor units of the billing currency. `is_enabled` is false when extra usage is off for the organization. The provider accepts `daily`, `weekly` and `monthly` but states that not every organization can use every period; the Console and the Spend Limits API guide describe monthly limits only. Sources disagree on availability: the Spend Limits API guide says the API serves Claude Enterprise organizations and `user` scope only, while the provider schema (newer, 2026-12-03) says Console organizations set `organization` and `workspace` limits in an early access preview. This module follows the provider schema and keeps the capability behind `spend_limit_api_enabled`. Not verified live. |
| `anthropic_beta_telemetry_destination` | beta | root | `headers_wo` is write-only (Terraform 1.11+) with `headers_wo_version`. `content_mode` defaults to `metadata_only`; removing it from configuration keeps the current value, so the module always sends it. At most 100 workspace IDs per list. API can disable a destination after sustained failure; read `state` and `delivery_health`. When the organization has a HIPAA, FERPA or K-12 data-handling restriction with Anthropic, destinations export only metadata regardless of `content_mode`. |
| `anthropic_beta_organization_webhook` | beta, feature-gated | no | The signing secret is not an attribute; it must be regenerated through the API after create and after every replacement. Terraform does not change `state`. Roadmap. |
| `anthropic_beta_environment` | beta | `modules/agent-environment` | Cloud networking `limited` or `unrestricted`; packages require `allow_package_managers`. |
| `anthropic_beta_vault` | beta | `modules/agent-environment` | Empty vault only. |
| `anthropic_beta_vault_credential` | beta | example only | Secrets are write-only. Credential `networking.limited.allowed_hosts` bounds where the secret is substituted. |
| `anthropic_beta_agent` | beta | no | Application artifact. Every change publishes a new version. System prompts, tool schemas and MCP URLs are stored in state. Tool `permission_policy` values: `always_allow`, `always_ask`, `auto`. |
| `anthropic_beta_deployment` | beta | no | Supports a per-session `budget` ceiling; the API pauses a deployment on non-retryable failures and Terraform does not resume it. |
| `anthropic_beta_memory_store`, `anthropic_beta_memory`, `anthropic_beta_skill` | beta | no | Application artifacts. Memory content is stored in state. |
| `anthropic_beta_tunnel`, `anthropic_beta_tunnel_certificate` | beta | no | Require a federation profile with `workspace:manage_tunnels` or `org:admin`. |
| `anthropic_beta_claude_tag_*` | beta, Enterprise | no | Claude in Slack. Out of scope for API governance. |
| `anthropic_beta_bedrock_*` | beta, `platform = "bedrock"` only | no | Amazon Bedrock projects are governed by AWS IAM, not by this module. |

## Provider data sources used for governance

| Data source | Used by this module | Notes |
| --- | --- | --- |
| `anthropic_workspace_rate_limits` | `modules/workspace` when `audit_rate_limits = true` | Read-only. With `include_inherited = true`, each limiter shows `source` (`workspace` override or inherited `organization`). There is no resource to set overrides. |
| `anthropic_rate_limits` | no | Organization limits per group (`model_group`, `batch`, `files`, `skills`, `token_count`, `web_search`). |
| `anthropic_effective_spend_limits`, `anthropic_beta_effective_spend_limits` | no | Per-member effective limits and period-to-date spend. Returns names and emails; reading it puts personal data in state. |
| `anthropic_organization_users`, `anthropic_organization_user` | no | Returns names and emails into state. The module takes user IDs instead. |
| `anthropic_rbac_roles`, `anthropic_rbac_role_permissions` | no | Enterprise. Read-only role catalog. |
| `anthropic_models` | no | Model lifecycle (`active`, `deprecated`, `retired`) and `retires_at`. Candidate for a deprecation check on the roadmap. |

## Not available in provider 0.1.0

| Need | Where it lives today |
| --- | --- |
| Developer API key creation, expiration, inventory, disable | Keys are created in the Console, where expiration is chosen once. The Admin API lists keys (`GET /v1/organizations/api_keys`, reporting `principal`, `scope`, `expires_at` and `status`) and can set `status = inactive`. IP allowlisting is a separate beta feature. |
| Workspace rate-limit overrides | [Rate Limits API](https://platform.claude.com/docs/en/manage-claude/rate-limits-api) or Console; Terraform can only read them. A workspace value above the organization limit is stored, but the lower of the two is enforced. |
| Spend notifications or alerts below a cap | Console email notifications per workspace (only when Anthropic bills the organization directly) or a FinOps platform. |
| Model allow-lists per workspace | Not exposed by the provider. |
| Invites and organization role assignment for people | Admin API, Console, SCIM. |
| Usage and cost reports | [Usage and Cost Analytics API](https://platform.claude.com/docs/en/manage-claude/usage-cost-analytics-api) (`/v1/organizations/analytics/usage` and the cost endpoint), which groups by workspace, API key and actor (user or service account) and reports the default workspace under its own `wrkspc_` ID. Data typically refreshes within 4 hours and can take up to 24. The legacy Usage and Cost API reports the default workspace as `workspace_id = null`. This module only emits the `cost_allocation` mapping. |
| Data residency outside the US | Not available: `workspace_geo` is `us` only and inference geos are `us` and `global`. |
| Data retention configuration | Zero data retention is an arrangement Anthropic enables per organization. The Compliance API Activity Feed retains data for 6 years. |
| Governing the default workspace | It cannot be renamed, archived or deleted, has no member list (access follows organization roles), and every service account is an implicit member with `workspace_user`. A spend limit on it might not count or stop Console playground, Managed Agents sessions and some Claude Code usage. This module does not manage it. |
