# terraform-anthropic-governance

Governance layer for Anthropic organizations, built on the official [`anthropics/anthropic`](https://registry.terraform.io/providers/anthropics/anthropic/latest/docs) Terraform provider.

It turns workspaces, spend caps, workload identity, telemetry and audit settings into reviewed configuration, and fails `terraform plan` when a required control is neither enforced, attested by an owner, nor covered by a time-boxed exception.

> The provider is a public beta (0.1.0, released 2026-12-03). Resources prefixed `beta_` call beta APIs. Organization and workspace spend limits are in early access. See [docs/capability-matrix.md](docs/capability-matrix.md).

## What it does

| Area | What the module does | Enforced by |
| --- | --- | --- |
| Workspace isolation | One workspace per team, application and environment, with stable keys and display names. | Anthropic |
| Cost allocation | Required `team`, `owner`, `cost_center`, `application`, `environment`, `data_classification` tags; `cost_allocation` output to join with the Usage and Cost Analytics API by workspace ID. | Terraform validation |
| Spend limits | Workspace caps and an organization backstop through `anthropic_beta_spend_limit`, or attested caps set elsewhere when the API is not enabled. | Anthropic, or attested |
| Access | Workspace roles keyed by user ID, admin count limits per profile. | Terraform validation, Anthropic |
| Workload identity | Service accounts with organization role `developer` only, federation rules bound to one workspace, `workspace:inference` scope and 900-second tokens by default, JTI replay protection on every issuer. | Anthropic |
| Data governance | Inference geography restriction, CMEK and user profile passthrough, telemetry `metadata_only` by default, content export limited to an explicit list of workspaces and blocked for `restricted` ones. | Anthropic, Terraform validation |
| Audit and observability | Compliance API state, OpenTelemetry destinations with write-only headers, rate-limit audit output, `governance_report` output. | Anthropic |
| Lifecycle safety | Deletion protection on by default for issuers and, outside the `sandbox` profile, for workspaces, service accounts and federation rules; the plan-time gate precedes every resource. | Anthropic, Terraform |
| Policy | Profiles (`sandbox`, `standard`, `strict`), requirement catalog, external control attestations, exceptions with expiry, plan-time gate. | Terraform validation |
| Managed agents | `modules/agent-environment`: limited egress by default, explicit confirmation for unrestricted networking, optional vault. | Anthropic |

What it does not do, and why, is listed in [docs/capability-matrix.md](docs/capability-matrix.md#not-available-in-provider-010): Developer API key lifecycle, rate-limit overrides, spend alerts, non-US workspace storage and retention settings have no provider resource. The module reports them as `external` or `unsupported` requirements instead of pretending to enforce them.

## Quick start

Requirements: Terraform 1.11 or later (write-only arguments), an organization credential with `org:admin` (see [docs/architecture.md](docs/architecture.md#credentials-and-bootstrap)).

```hcl
terraform {
  required_version = ">= 1.11.0"

  required_providers {
    anthropic = {
      source  = "anthropics/anthropic"
      version = "0.1.0"
    }
  }
}

provider "anthropic" {
  organization_id = var.organization_id
}

module "anthropic_governance" {
  source = "github.com/<org>/terraform-anthropic-governance?ref=<commit-sha>"

  organization_external_controls = {
    org_spend_cap = {
      owner     = "finops"
      reference = "https://wiki.example.com/finops/anthropic-console-caps"
    }
  }

  workspaces = {
    support-bot-prod = {
      profile = "strict"
      ownership = {
        team                = "customer-support"
        owner               = "support-platform"
        cost_center         = "cc-3100"
        application         = "support-bot"
        environment         = "prod"
        data_classification = "confidential"
      }
      data_residency = {
        allowed_inference_geos = ["us"]
        default_inference_geo  = "us"
      }
      external_controls = {
        spend_cap    = { owner = "finops", reference = "FIN-101" }
        spend_alerts = { owner = "finops", reference = "FIN-102" }
      }
    }
  }
}
```

When the organization has the spend limit API, set `spend_limit_api_enabled = true` and declare `spend_limit` and `organization_spend_limit` instead of attesting them.

A plan that misses a control stops with a message such as:

```text
Governance requirements not met:
- workspace support-bot-prod: requirement 'spend_alerts' is not met (external). Record an external_controls entry with the owner and evidence reference of the control that enforces it.
```

## Examples

- [examples/basic](examples/basic): one sandbox workspace with attested console caps.
- [examples/enterprise](examples/enterprise): applications x environments generated from two maps, GitHub Actions federation, native caps, Compliance API and OpenTelemetry export.
- [examples/agent-sandbox](examples/agent-sandbox): Managed Agents environment with limited egress and a write-only vault credential.

## Documentation

- [Architecture, boundaries and risks](docs/architecture.md)
- [Provider capability matrix and requirement catalog](docs/capability-matrix.md)
- [Governance profiles, cap sizing, exceptions](docs/governance-profiles.md)
- [Control mapping: SOC 2, ISO 27001, NIST AI RMF, CIS, GDPR, LGPD](docs/controls-mapping.md)
- [Operations: state security, pipelines, drift, imports, recovery](docs/operations.md)
- [Roadmap](docs/roadmap.md)
- [Upgrading](UPGRADING.md)

The control mapping shows where this configuration can support audit evidence. Using this module does not make an organization compliant with or certified against any framework.

## Development

```bash
just --list
just check
```

`just check` runs `terraform fmt -check`, `validate` for every module and example, `tflint`, `terraform test` with a mocked provider, `trivy`, `checkov` and the terraform-docs drift check. Tests never call the Anthropic API.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.11.0 |
| anthropic | >= 0.1.0, < 0.2.0 |

## Providers

| Name | Version |
| ---- | ------- |
| anthropic | >= 0.1.0, < 0.2.0 |
| terraform | n/a |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| organization_requirements | ./modules/requirements | n/a |
| workspace | ./modules/workspace | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [anthropic_beta_spend_limit.organization](https://registry.terraform.io/providers/anthropics/anthropic/latest/docs/resources/beta_spend_limit) | resource |
| [anthropic_beta_telemetry_destination.this](https://registry.terraform.io/providers/anthropics/anthropic/latest/docs/resources/beta_telemetry_destination) | resource |
| [anthropic_compliance_settings.this](https://registry.terraform.io/providers/anthropics/anthropic/latest/docs/resources/compliance_settings) | resource |
| [anthropic_federation_issuer.this](https://registry.terraform.io/providers/anthropics/anthropic/latest/docs/resources/federation_issuer) | resource |
| [terraform_data.governance_gate](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| compliance_api | Desired Compliance API state: `enabled`, `disabled`, or null to leave it unmanaged. Removing the resource does not change the API; set `disabled` first to turn it off. | `string` | `null` | no |
| default_profile | Profile for workspaces that do not set one. | `string` | `"standard"` | no |
| federation_issuers | External OIDC issuers trusted for workload identity federation, keyed by issuer name (organization-unique slug). JTI replay protection is always on. Do not declare the issuer behind the Console-created org:admin bootstrap rule here; the API refuses updates to it. | ```map(object({ issuer_url = string max_jwt_lifetime_seconds = optional(number, 3600) deletion_protection = optional(bool, true) jwks = optional(object({ discovery_base = optional(string) explicit_url = optional(string) ca_cert_pem = optional(string) })) }))``` | `{}` | no |
| max_exception_days | Longest allowed exception horizon, in days from the plan time, for every scope. At most 365. | `number` | `180` | no |
| organization_exceptions | Time-boxed risk acceptances for organization requirements, keyed by requirement. `expires_on` is YYYY-MM-DD. | ```map(object({ owner = string reason = string expires_on = string }))``` | `{}` | no |
| organization_external_controls | Attestations for organization requirements enforced outside Terraform, keyed by requirement. | ```map(object({ owner = string reference = string }))``` | `{}` | no |
| organization_requirements | Organization-level requirements added to the baseline (`org_spend_cap`). See docs/capability-matrix.md for the catalog. | `set(string)` | `[]` | no |
| organization_spend_limit | Organization-wide backstop cap, in minor units of the billing currency. It always applies, even when workspace caps add up to more. Not every organization can use every `period`; the Console sets monthly limits. | ```object({ amount_minor_units = number period = optional(string, "monthly") })``` | `null` | no |
| spend_limit_api_enabled | Whether Anthropic enabled the early-access organization and workspace spend limit API for the organization. Self-declared: the module cannot verify it. When false, spend caps must be set outside Terraform and attested. | `bool` | `false` | no |
| telemetry_destinations | OpenTelemetry (OTLP/HTTP) destinations, keyed by a stable identifier. `workspaces` selects coverage by workspace key: `all = true`, `include`, or `all = true` with `exclude`. `all` covers every workspace in the organization, including ones this module does not manage and ones created later. `content_mode = "content"` exports prompts and completions; it requires `allow_content_export = true` and an `include` list. | ```map(object({ endpoint_url = string display_name = optional(string) workspaces = object({ all = optional(bool, false) include = optional(set(string), []) exclude = optional(set(string), []) }) enabled = optional(bool, true) content_mode = optional(string, "metadata_only") allow_content_export = optional(bool, false) max_content_bytes = optional(number) traces_endpoint_url = optional(string) headers_wo_version = optional(number) }))``` | `{}` | no |
| telemetry_headers | Request headers per telemetry destination key, such as the collector's authorization header. Write-only: never stored in state or plans. Change the destination's headers_wo_version to send new values. | `map(map(string))` | `{}` | no |
| workspaces | Governed workspaces keyed by a stable identifier. The key is the Terraform address; `name` defaults to it and can change without moving state. See modules/workspace for each attribute. `federation.issuer` is a key of `federation_issuers` or an existing issuer ID (`fdis_...`). | ```map(object({ name = optional(string) profile = optional(string) display_color = optional(string) ownership = object({ team = string owner = string cost_center = string application = string environment = string data_classification = string }) extra_tags = optional(map(string), {}) data_residency = optional(object({ workspace_geo = optional(string) allowed_inference_geos = optional(list(string)) default_inference_geo = optional(string) })) external_key_id = optional(string) user_profile_id = optional(string) deletion_protection = optional(bool) members = optional(map(string), {}) service_accounts = optional(map(object({ description = optional(string) role = optional(string, "workspace_developer") federation = optional(object({ issuer = string rule_name = optional(string) oauth_scope = optional(string, "workspace:inference") audience = optional(string) claims = optional(map(string)) subject_prefix = optional(string) condition = optional(string) token_lifetime_seconds = optional(number, 900) })) })), {}) spend_limit = optional(object({ amount_minor_units = number period = optional(string, "monthly") })) requirements = optional(set(string), []) external_controls = optional(map(object({ owner = string reference = string })), {}) exceptions = optional(map(object({ owner = string reason = string expires_on = string })), {}) audit_rate_limits = optional(bool, false) }))``` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| cost_allocation | One allocation record per workspace for joining Usage and Cost Analytics API rows (grouped by workspace) to team, cost center, application, environment and owner. |
| federation_issuer_ids | Federation issuer IDs keyed by issuer name. |
| governance_report | Control status for the organization and every workspace: enforced (native or terraform), attested_external or accepted_exception, with owner, evidence reference and expiry. |
| organization_spend_limit | Organization spend limit ID and `is_enabled`, or null when Terraform does not manage it. `is_enabled` is false while extra usage is switched off for the organization; the amount is kept and applies again when it is switched back on. |
| rate_limits | Rate limits per workspace for workspaces with audit_rate_limits = true. |
| service_accounts | Service accounts keyed by workspace key, then by name, with their federation rule IDs. |
| telemetry_destination_ids | OpenTelemetry destination IDs keyed by destination key. |
| workspaces | Workspace IDs, names and tags keyed by workspace key. |
<!-- END_TF_DOCS -->

## License

Apache License 2.0. See [LICENSE](LICENSE).
