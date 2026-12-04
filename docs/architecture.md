# Architecture

## Problem

An organization adopting Claude at scale accumulates workspaces, people, keys and agents faster than any console review can track. The recurring failures are:

- A non-production workspace with no cap spends a month of budget in days.
- Keys and workspaces have no recorded owner, team or cost center, so spend cannot be allocated and idle units cannot be retired safely.
- Personal, shared and automation usage mix in the same workspace and the same keys.
- Long-lived API keys sit in CI secrets with organization-wide reach.
- Telemetry, audit and data-residency settings differ per workspace because each was configured by hand.
- Reports and dashboards are described as controls even though nothing blocks the spend or the access.

This module turns those into declared, reviewed and testable configuration, and states plainly which parts Anthropic enforces, which parts Terraform only validates, and which parts must be enforced elsewhere.

## Principles applied

| Principle | Decision |
| --- | --- |
| Secure by default | Deletion protection on (except `sandbox`), federation instead of keys, `workspace:inference` scope, 900-second tokens, issuer JTI replay protection on, telemetry `metadata_only`, agent egress `limited`. |
| Fail closed | A required control that is not configured, attested or excepted fails `terraform plan` through a precondition on `terraform_data.governance_gate`. Unsupported controls cannot be attested away. Expired exceptions fail the plan. |
| Never simulate enforcement | `spend_limit` without the spend limit API fails the plan instead of being dropped. Requirements carry their mechanism into the report, so an attested external control is never reported as `native`. |
| No unnecessary dependencies | Only `anthropics/anthropic`. No `time`, `null` or `external` providers, no scripts at plan time. |
| Declarative and predictable | No data source lookups by email or name; IDs are inputs. Map keys are stable Terraform addresses, separate from display names. |
| Scale | `for_each` over a map of workspaces; per-workspace checks run in the workspace module, so one bad workspace names itself in the error. |

## Module boundaries

```text
terraform-anthropic-governance (root: organization layer)
|-- federation issuers           anthropic_federation_issuer
|-- organization spend cap       anthropic_beta_spend_limit (scope organization)
|-- compliance API state         anthropic_compliance_settings
|-- telemetry destinations       anthropic_beta_telemetry_destination
|-- organization requirements    modules/requirements + terraform_data gate
`-- for_each workspace -> modules/workspace
    |-- anthropic_workspace (tags, data residency, CMEK, user profile)
    |-- anthropic_beta_spend_limit (scope workspace)
    |-- anthropic_workspace_member
    |-- anthropic_service_account + anthropic_workspace_service_account
    |-- anthropic_federation_rule (one workspace, never all)
    |-- anthropic_workspace_rate_limits (data, optional audit)
    `-- workspace requirements      modules/requirements + terraform_data gate

modules/agent-environment (separate state, workspace-scoped credential)
|-- anthropic_beta_environment (limited egress by default)
`-- anthropic_beta_vault
```

Why these boundaries:

- Organization resources need an `org:admin` credential; Managed Agents resources need a credential that acts in one workspace and cannot use an Admin API key. Different credentials mean different provider blocks and, in practice, different pipelines and states. `modules/agent-environment` is therefore not called by the root module.
- `modules/workspace` is usable on its own for teams that run one state per workspace. The root module adds what only makes sense once per organization: issuers, the organization cap, telemetry and the Compliance API.
- `modules/requirements` has no provider. It evaluates a catalog and returns a report and a violation list, so the same semantics apply at both scopes and the logic is unit-tested without mocks.
- Not wrapped: agents, skills, memory, deployments, tunnels, Claude Tag, Bedrock resources. They are application artifacts owned by product teams, not governance. Wrapping them would copy the provider schema without adding a control.

## Control model

See [capability-matrix.md](capability-matrix.md) for the full catalog. The gate evaluates each required control:

```text
native or terraform, configured        -> enforced
external, with external_controls entry -> attested_external
any, with active exception             -> accepted_exception
anything else                          -> plan fails with the reason
```

Profiles (`sandbox`, `standard`, `strict`) only choose the default requirement set and a few numeric limits. See [governance-profiles.md](governance-profiles.md).

## Credentials and bootstrap

| Step | Who | Credential |
| --- | --- | --- |
| 1. Create a service account with organization role `admin` and an `org:admin` federation rule for the platform pipeline, on a dedicated issuer. | Organization admin, in the Claude Console. The API refuses rules with scopes other than `workspace:developer` and `workspace:inference`, and refuses updates to an issuer that backs such a rule. Match the rule to one exact subject, such as a protected branch or a reviewed GitHub environment; a trailing `*` on a repository subject also matches pull request runs. | Console session. |
| 2. Apply the root module. | Platform pipeline. | Federation profile from step 1, or `ant auth login --scope org:admin` at a terminal. Admin API keys cannot manage service accounts or federation. |
| 3. Apply agent configurations. | Product team pipelines. | Federation profile from a rule this module created with `workspace:developer`, bound to that team's workspace. |

Step 1 is outside Terraform by design of the API: a federated token cannot set `organization_role = admin` on any service account. The module always sends `organization_role = developer`.

Do not declare the bootstrap issuer in `federation_issuers`: the API would refuse this module's updates to it. Anthropic's guidance is to register a dedicated issuer for the bootstrap rule so that the issuers behind workspace-scoped rules stay updatable. The documentation does not state whether two issuers may share one `issuer_url`; confirm that in a test organization when the bootstrap pipeline and the workloads use the same identity provider.

A workload that only calls Claude needs `workspace:inference` (the module default). A pipeline that manages Managed Agents resources with Terraform needs `workspace:developer`; no other scope works for those resources.

## Risks and limitations

| Risk | Effect | Mitigation in this module | Residual |
| --- | --- | --- | --- |
| Provider is a public beta; minor versions can break configurations. | Unattended applies fail or plan differently. | Provider constraint `>= 0.1.0, < 0.2.0`; examples pin `0.1.0` with committed lock files; [UPGRADING.md](../UPGRADING.md) lists re-verification steps. | A 0.1.x patch can still change behavior. |
| State holds the organization layout, issuers, tags and workspace membership. | State readers learn who can act where. | No emails in inputs; members keyed by user ID; no `organization_users` lookups; telemetry headers write-only. | State remains sensitive; see [operations.md](operations.md). |
| Workspace destroy archives it and its API keys permanently. | Outage for every consumer of the workspace. | `deletion_protection` default true outside sandbox; removal of a map entry fails the plan while protection is on. | `sandbox` workspaces can be destroyed in one apply. |
| Spend limit replacement. | Changing `period` deletes the old limit before creating the new one; a failed create leaves no cap. A forced replacement (`-replace`) with `create_before_destroy` would be worse: create is an upsert on scope and period, so the old instance's delete would remove the limit the new instance took over. | The module keeps Terraform's default order and does not set `create_before_destroy`. | Follow [operations.md](operations.md#spend-limit-replacement); the gap is seconds long when the create succeeds. Not exercised against the live API. |
| Spend limit API is early access for organization and workspace scopes. | Apply fails with an API error, or caps silently do not exist if dropped. | `spend_limit_api_enabled` defaults to false; caps then require attestation; a declared cap with the flag off fails the plan. | The flag is self-declared. |
| Caps sized from incident months. | A cap that never triggers, or one that stops production. | Documented sizing rules in [governance-profiles.md](governance-profiles.md); caps live next to ownership in review. | Sizing is a human decision. |
| The default workspace is outside the module. | It cannot be archived, access follows organization roles, every service account is an implicit member, and a spend limit on it might not stop Console, Managed Agents or Claude Code usage. | None. | Keep workloads out of it; rely on the organization cap; review organization roles (`admin_access_review`). |
| Workspace count. | The API allows 1,000 active workspaces per organization by default and returns HTTP 400 `Workspace limit reached` beyond it. | None. | Ask Anthropic for a higher limit before reaching it. |
| US-only inference costs more. | `inference_geo = us` is billed at 1.1x on Claude 4.6 and later models, so the `strict` profile raises unit cost. | Documented in [governance-profiles.md](governance-profiles.md). | Size caps with the multiplier. |
| Federation rule enabled in another workspace outside Terraform. | Wider token reach than declared; a normal plan shows no diff. | Rules are created with one workspace and `applies_to_all_workspaces = false`. | Detect with scheduled `terraform plan -refresh-only` (see [operations.md](operations.md)). |
| Out-of-band Console changes (roles, caps, rate limits). | Declared and live state diverge. | Scheduled plan with `-detailed-exitcode`; `audit_rate_limits` output. | Resources this module does not manage are invisible to it. |
| Interrupted create (5xx, dropped connection). | Object exists but is not in state; the provider does not retry most creates. | Stable names make duplicates visible; [operations.md](operations.md) has the import procedure. | Manual recovery. |
| Eventual consistency between workspace, membership and rule creation. | A rule exchange can fail if the service account is not yet a member. | `depends_on` orders the rule after the membership. | Read-after-write timing of the API is not documented. |
| API rate limiting at hundreds of workspaces. | Slow plans. | The provider resends a request answered with 429 after the wait the API asks for and warns when an operation waited; rate-limit audit is opt-in because it adds one read per workspace. | Use `-parallelism` if plans hit limits. |
| Governance gap during the first apply. | Resources exist briefly before their cap or membership. | Caps and memberships are in the same apply as the workspace; the gate runs before any create. | Seconds between workspace create and cap create. |
| Attestations are claims. | An attested control may not exist. | Attestations need owner and evidence reference and appear in `governance_report`. | Review attestations on a schedule. |
