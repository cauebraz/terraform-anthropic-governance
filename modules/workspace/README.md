# workspace

One governed Anthropic workspace: tags and ownership, profile limits, members, service accounts with single-workspace federation, spend cap, data residency, and a plan-time governance gate.

Use it through the root module, or directly when each workspace has its own state. The caller's provider block needs an `org:admin` credential.

```hcl
module "payments_prod" {
  source = "github.com/cauebraz/terraform-anthropic-governance//modules/workspace?ref=946c79501c90f8ad9cb9cabd58208d3b13ea226e" # v0.1.0

  name    = "payments-api-prod"
  profile = "strict"

  ownership = {
    team                = "payments"
    owner               = "payments-platform"
    cost_center         = "cc-1200"
    application         = "payments-api"
    environment         = "prod"
    data_classification = "restricted"
  }

  data_residency = {
    allowed_inference_geos = ["us"]
    default_inference_geo  = "us"
  }

  spend_limit_api_enabled = true
  spend_limit             = { amount_minor_units = 250000 }

  external_controls = {
    spend_alerts = { owner = "finops", reference = "FIN-42" }
  }

  service_accounts = {
    payments-prod-deploy = {
      role = "workspace_developer"
      federation = {
        issuer_id   = "fdis_01..."
        oauth_scope = "workspace:developer"
        claims = {
          repository_id = "123456789"
          environment   = "prod"
          event_name    = "push"
        }
      }
    }
  }
}
```

See [docs/governance-profiles.md](../../docs/governance-profiles.md) and [docs/capability-matrix.md](../../docs/capability-matrix.md).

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
| requirements | ../requirements | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [anthropic_beta_spend_limit.this](https://registry.terraform.io/providers/anthropics/anthropic/latest/docs/resources/beta_spend_limit) | resource |
| [anthropic_federation_rule.this](https://registry.terraform.io/providers/anthropics/anthropic/latest/docs/resources/federation_rule) | resource |
| [anthropic_service_account.this](https://registry.terraform.io/providers/anthropics/anthropic/latest/docs/resources/service_account) | resource |
| [anthropic_workspace.this](https://registry.terraform.io/providers/anthropics/anthropic/latest/docs/resources/workspace) | resource |
| [anthropic_workspace_member.this](https://registry.terraform.io/providers/anthropics/anthropic/latest/docs/resources/workspace_member) | resource |
| [anthropic_workspace_service_account.this](https://registry.terraform.io/providers/anthropics/anthropic/latest/docs/resources/workspace_service_account) | resource |
| [terraform_data.governance_gate](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |
| [anthropic_workspace_rate_limits.this](https://registry.terraform.io/providers/anthropics/anthropic/latest/docs/data-sources/workspace_rate_limits) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| name | Workspace display name. Renaming updates the workspace in place. | `string` | n/a | yes |
| ownership | Accountability metadata written to workspace tags and the cost allocation output. `owner` should be a team alias or group, not a personal email. | ```object({ team = string owner = string cost_center = string application = string environment = string data_classification = string })``` | n/a | yes |
| audit_rate_limits | Reads the workspace's rate-limit overrides into the `rate_limits` output. Rate limits are read-only in provider 0.1.x. | `bool` | `false` | no |
| data_residency | Inference geography controls. `allowed_inference_geos = null` keeps the API default (`unrestricted`). `workspace_geo` is immutable after creation. | ```object({ workspace_geo = optional(string) allowed_inference_geos = optional(list(string)) default_inference_geo = optional(string) })``` | `null` | no |
| deletion_protection | Overrides the profile default. Destroying a workspace archives it and its Developer API keys permanently. | `bool` | `null` | no |
| display_color | Hex color shown in the Claude Console. | `string` | `null` | no |
| exception_warning_days | Exceptions that expire within this many days of the plan time are listed in `expiring_exceptions`. | `number` | `30` | no |
| exceptions | Time-boxed risk acceptances, keyed by requirement. `expires_on` is YYYY-MM-DD. | ```map(object({ owner = string reason = string expires_on = string }))``` | `{}` | no |
| external_controls | Attestations for requirements enforced outside Terraform, keyed by requirement. | ```map(object({ owner = string reference = string }))``` | `{}` | no |
| external_key_id | CMEK configuration ID (`ekey_...`, or a KMS key ARN on Claude Platform on AWS). Write-once: it cannot be detached or replaced after attachment. | `string` | `null` | no |
| extra_tags | Additional workspace tags. Keys must not start with `anthropic` and must not override the governance tags. | `map(string)` | `{}` | no |
| input_path | Prefix that locates this workspace's inputs in the caller's configuration, used in violation messages. The root module sets it. | `string` | `""` | no |
| max_exception_days | Longest allowed exception horizon, in days from the plan time. | `number` | `180` | no |
| members | Workspace roles keyed by user ID (`user_...`). Organization admins and billing members cannot be added; they hold a role in every workspace. | `map(string)` | `{}` | no |
| profile | Governance profile: `sandbox`, `standard` or `strict`. See docs/governance-profiles.md. | `string` | `"standard"` | no |
| requirements | Requirements added to the profile's set. See docs/capability-matrix.md for the catalog. | `set(string)` | `[]` | no |
| service_accounts | Service accounts for this workspace, keyed by name (organization-unique slug), with organization role `developer`. `federation` adds a rule bound only to this workspace. | ```map(object({ description = optional(string) role = optional(string, "workspace_developer") federation = optional(object({ issuer_id = string rule_name = optional(string) oauth_scope = optional(string, "workspace:inference") audience = optional(string) claims = optional(map(string)) subject_prefix = optional(string) condition = optional(string) token_lifetime_seconds = optional(number, 900) })) }))``` | `{}` | no |
| spend_limit | Workspace spend cap. `amount_minor_units` is in the minor unit of the billing currency: 50000 is 500.00 in USD. Changing `period` deletes the limit and creates a new one. | ```object({ amount_minor_units = number period = optional(string, "monthly") })``` | `null` | no |
| spend_limit_api_enabled | Whether Anthropic enabled the early-access spend limit API. The module cannot verify it. When false, `spend_cap` must be attested in `external_controls`. | `bool` | `false` | no |
| user_profile_id | User profile bound to the workspace. Every inference request must then name it. Write-once. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| cost_allocation | Allocation record for joining Usage and Cost Analytics API rows (grouped by workspace) to the organization's ownership dimensions. |
| expiring_exceptions | Active exceptions of this workspace that expire within `exception_warning_days`, keyed by requirement. |
| governance_report | Per-requirement result for this workspace: status, mechanism, detail, owner, reference and expires_on. |
| id | Workspace ID (`wrkspc_...`). |
| name | Workspace display name. |
| rate_limits | Workspace rate limits with their source (`workspace` override or inherited `organization`), when audit_rate_limits is true. |
| requirement_catalog | Every requirement key this workspace accepts, with its mechanism, whether this workspace requires it and whether the configuration satisfies it. |
| service_accounts | Service accounts keyed by name, with their federation rule ID when federation is configured. Use `federation_rule_id` in the workload's federation profile. |
| spend_limit_id | Spend limit ID (`spl_...`), or null when the cap is not managed by Terraform. |
| tags | Tags written to the workspace, including the governance tags. |
<!-- END_TF_DOCS -->
