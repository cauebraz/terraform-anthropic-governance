# Architecture

The module declares workspaces, caps, identities and telemetry as code, and fails the plan when a required control is not enforced, attested or excepted. Each control states who enforces it: Anthropic, Terraform validation, or a system outside the module.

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

- The root module needs an `org:admin` credential. Managed Agents resources need a workspace-scoped credential and reject Admin API keys, so `modules/agent-environment` lives in its own state and the root module does not call it.
- `modules/workspace` works alone for teams that keep one state per workspace.
- `modules/requirements` has no provider. Both scopes use it, and its tests need no mocks.
- Agents, skills, memory, deployments, tunnels, Claude Tag and Bedrock resources are not wrapped. They are application artifacts; use the provider directly.

## Control model

The gate is a precondition on `terraform_data.governance_gate`, and every resource depends on it.

```text
native or terraform, configured        -> enforced
external, with external_controls entry -> attested_external
any, with active exception             -> accepted_exception
anything else                          -> plan fails with the reason
```

The catalog is in [capability-matrix.md](capability-matrix.md). Profiles choose the default requirement set and a few limits; see [governance-profiles.md](governance-profiles.md).

## Credentials and bootstrap

| Step | Who | Credential |
| --- | --- | --- |
| 1. Create a service account with organization role `admin` and an `org:admin` federation rule, on a dedicated issuer. | Organization admin, in the Claude Console. | Console session. |
| 2. Apply the root module. | Platform pipeline. | Federation profile from step 1, or `ant auth login --scope org:admin`. Admin API keys cannot manage service accounts or federation. |
| 3. Apply agent configurations. | Product team pipelines. | Federation profile from a `workspace:developer` rule this module created for that team's workspace. |

- Step 1 cannot be done in Terraform: the API accepts only `workspace:developer` and `workspace:inference` rules, and a federated token cannot set `organization_role = admin`.
- Match the bootstrap rule to one exact subject, such as a protected branch or a reviewed GitHub environment. A trailing `*` on a repository subject also matches pull request runs.
- Keep the bootstrap issuer out of `federation_issuers`: the API refuses updates to an issuer that backs an `org:admin` rule. The documentation does not say whether two issuers may share one `issuer_url`.
- `workspace:inference` (the default) is enough to call Claude. Managing Managed Agents resources with Terraform needs `workspace:developer`.

## Risks and limitations

Nothing here was exercised against a live organization.

| Risk | Mitigation | Residual |
| --- | --- | --- |
| The provider is a public beta; a minor version can break configurations. | Constraint `>= 0.1.0, < 0.2.0`; examples pin `0.1.0` with lock files. | A patch release can still change behavior. |
| State holds the organization layout and workspace membership. | Members are keyed by user ID, no email lookups, telemetry headers are write-only. | State stays sensitive; see [operations.md](operations.md). |
| Destroying a workspace archives it and its API keys permanently. | Deletion protection on outside `sandbox`. | A `sandbox` workspace can be destroyed in one apply. |
| Changing a spend limit `period` deletes the old limit before creating the new one. | See [operations.md](operations.md#spend-limit-replacement). | No cap exists if the create fails. |
| The spend limit API is early access for organization and workspace scopes. | `spend_limit_api_enabled` defaults to false; a cap declared with the flag off fails the plan. | The flag is self-declared. |
| The default workspace cannot be archived, every service account is an implicit member, and a spend limit there might not stop Console, Managed Agents or Claude Code usage. | None; the module does not manage it. | Keep workloads out of it and rely on the organization cap. |
| A federation rule enabled in another workspace outside Terraform shows no diff in a normal plan. | Rules are created with one workspace and `applies_to_all_workspaces = false`. | Only a refresh-only plan shows it. |
| The provider does not retry most creates after a server error. | Stable, organization-unique names. | Manual import; see [operations.md](operations.md#recovering-from-a-failed-apply). |
| Attestations are claims the module cannot verify. | Owner and evidence reference are required and appear in `governance_report`. | Review them on a schedule. |
| Profile, environment and data classification are declared by the caller. | `sandbox` is rejected for `prod`; classification is limited per profile. | A false declaration passes; review it in code review. |

Other limits: an organization holds 1,000 workspaces by default, and US-only inference is billed at 1.1x on Claude 4.6 and later models.
