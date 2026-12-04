# Roadmap

An item ships once the provider supports it and it is verified against a live organization.

## 0.2

- Acceptance tests against a dedicated test organization.
- Spend limit replacement, takeover and `is_enabled` behavior verified live.
- Whether two federation issuers may share one `issuer_url`, verified live.
- Federation rules spanning several named workspaces (`anthropic_federation_rule_workspace`), never `applies_to_all_workspaces`.
- A `check` block that warns when configuration references a model `anthropic_models` reports as deprecated.

## 0.3

- RBAC groups and per-user spend limits for Claude Enterprise organizations.
- Organization webhooks, with a documented signing-secret handoff.

## Depends on Anthropic

| Capability | Requirement it would move to `native` |
| --- | --- |
| Rate-limit override resource | `rate_limit_isolation` |
| Spend notification resource | `spend_alerts` |
| Developer API key resource or expiry policy | `api_key_lifecycle` |
| Non-US `workspace_geo` | `eu_data_residency` |
| Spend limits out of early access | `spend_cap`, `org_spend_cap` |

## Not planned

- Wrapping agents, skills, memory, deployments, tunnels and Claude Tag resources.
- Usage and cost ingestion or dashboards.
- Bedrock and Vertex governance; AWS and Google Cloud IAM and budgets cover those.
