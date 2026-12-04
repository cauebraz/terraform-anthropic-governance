# Roadmap

Each item ships only once the provider or API supports it and it is verified against a live organization. Items that depend on Anthropic are marked.

## 0.1 (this release)

- Root organization module: workspaces at scale, federation issuers, organization cap, Compliance API state, OpenTelemetry destinations, governance gate and report.
- `modules/workspace`: tags and ownership, profiles, members, service accounts with single-workspace federation, workspace cap, data residency, CMEK and user profile passthrough, rate-limit audit.
- `modules/requirements`: provider-free control evaluation.
- `modules/agent-environment`: Managed Agents environment with limited egress and an optional vault.
- Offline tests with `mock_provider`, CI with fmt, validate, tflint, tests, trivy, checkov and docs checks.

## 0.2

- Live acceptance tests against a dedicated test organization, run on a schedule and before release, with deletion protection disabled only in that organization.
- Spend limit replacement, takeover and `is_enabled` behavior verified against the live API.
- Whether two federation issuers may share one `issuer_url`, verified against the live API.
- Federation rules spanning several named workspaces (`anthropic_federation_rule_workspace`), still never `applies_to_all_workspaces`.
- Model lifecycle check: a `check` block warning when configuration references models that `anthropic_models` reports as `deprecated` with a `retires_at` inside a horizon.
- Organization webhooks (beta, feature-gated) with a documented signing-secret handoff.

## 0.3

- RBAC groups for Claude Enterprise organizations, limited to `direct` groups; SCIM-sourced groups stay with the IdP.
- Per-user spend limits for Claude Enterprise organizations.
- CMEK helper for the Claude API flow (create, validate, attach) once validation is exposed by the provider.

## Depends on Anthropic

| Capability | Requirement it would move to `native` |
| --- | --- |
| Rate-limit override resource | `rate_limit_isolation` |
| Spend notification resource | `spend_alerts` |
| Developer API key resource or expiry policy | `api_key_lifecycle` |
| Non-US `workspace_geo` | `eu_data_residency` |
| Organization and workspace spend limits out of early access | `spend_cap`, `org_spend_cap` default to native |
| Per-workspace model allow-list | new requirement |

## Not planned

- Wrapping agents, skills, memory, deployments, tunnels and Claude Tag resources. They are application artifacts; use the provider directly.
- Usage and cost ingestion or dashboards. The module emits `cost_allocation` for FinOps platforms to join.
- Bedrock and Vertex governance. AWS and Google Cloud IAM and budgets govern those.
