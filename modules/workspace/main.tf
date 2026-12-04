locals {
  deletion_protection = coalesce(var.deletion_protection, local.profile.deletion_protection)

  tags = merge(var.extra_tags, {
    team                = var.ownership.team
    owner               = var.ownership.owner
    cost_center         = var.ownership.cost_center
    application         = var.ownership.application
    environment         = var.ownership.environment
    data_classification = var.ownership.data_classification
    governance_profile  = var.profile
    managed_by          = "terraform"
  })

  federated = { for k, sa in var.service_accounts : k => sa if sa.federation != null }

  admin_count = length([for r in values(var.members) : r if r == "workspace_admin"])

  rbac_findings = concat(
    local.admin_count > local.profile.max_workspace_admins ? ["${local.admin_count} workspace_admin members exceed the ${var.profile} maximum of ${local.profile.max_workspace_admins}"] : [],
    [for k, sa in var.service_accounts : "service account '${k}' role ${sa.role} is not allowed in ${var.profile}" if !contains(local.profile.allowed_service_account_roles, sa.role)],
    [for k, sa in local.federated : "service account '${k}' token lifetime ${sa.federation.token_lifetime_seconds}s exceeds the ${var.profile} maximum of ${local.profile.max_token_lifetime_seconds}s" if sa.federation.token_lifetime_seconds > local.profile.max_token_lifetime_seconds],
    [for k, sa in local.federated : "service account '${k}' uses a wildcard subject_prefix, which ${var.profile} does not allow" if !local.profile.allow_subject_prefix_wildcard && endswith(coalesce(sa.federation.subject_prefix, "-"), "*")],
  )

  inference_geo_restricted = try(
    length(var.data_residency.allowed_inference_geos) > 0 && length(setintersection(var.data_residency.allowed_inference_geos, ["unrestricted", "global"])) == 0,
    false
  )

  unfederated = [for k, sa in var.service_accounts : k if sa.federation == null]

  catalog = {
    ownership_tags = {
      mechanism = "terraform"
      satisfied = true
      detail    = "team, owner, cost_center, application, environment and data_classification are validated at plan time and written to workspace tags"
    }
    member_least_privilege = {
      mechanism = "terraform"
      satisfied = length(local.rbac_findings) == 0
      detail    = length(local.rbac_findings) == 0 ? "the ${length(var.members)} members and ${length(var.service_accounts)} service accounts declared here are within the ${var.profile} profile limits; memberships granted outside Terraform and organization admins are not visible to this check" : join("; ", local.rbac_findings)
    }
    spend_cap = {
      mechanism = var.spend_limit_api_enabled ? "native" : "external"
      satisfied = var.spend_limit != null
      detail    = var.spend_limit_api_enabled ? "anthropic_beta_spend_limit with workspace scope blocks metered spend above the cap" : "workspace spend limit API not enabled for the organization; the cap must be set and owned outside Terraform"
    }
    inference_geo_restricted = {
      mechanism = "native"
      satisfied = local.inference_geo_restricted
      detail    = "data_residency.allowed_inference_geos excludes global and unrestricted, so the API rejects requests for any other inference geo"
    }
    cmek = {
      mechanism = "native"
      satisfied = var.external_key_id != null
      detail    = "workspace data is encrypted with a customer-managed key (external_key_id)"
    }
    customer_user_profile = {
      mechanism = "native"
      satisfied = var.user_profile_id != null
      detail    = "every inference request must name the bound user profile"
    }
    workload_identity_federation = {
      mechanism = "terraform"
      satisfied = length(local.unfederated) == 0
      detail    = length(local.unfederated) == 0 ? "all ${length(var.service_accounts)} service accounts declared here authenticate through federation; API keys and service accounts created outside Terraform are not visible to this check" : "service accounts without federation: ${join(", ", local.unfederated)}"
    }
    spend_alerts = {
      mechanism = "external"
      satisfied = false
      detail    = "provider 0.1.x has no spend alert resource; alerts below the cap need a Console email notification (available when Anthropic bills the organization directly) or a FinOps tool"
    }
    rate_limit_isolation = {
      mechanism = "external"
      satisfied = false
      detail    = "workspace rate-limit overrides are read-only in provider 0.1.x; set them in the Claude Console or the Rate Limits API"
    }
    api_key_lifecycle = {
      mechanism = "external"
      satisfied = false
      detail    = "Developer API keys are not a provider resource; expiration is set at creation in the Console, and inventory and disabling run through the Admin API"
    }
    zero_data_retention = {
      mechanism = "external"
      satisfied = false
      detail    = "zero data retention is an arrangement Anthropic enables per organization; no API or provider setting controls it"
    }
    eu_data_residency = {
      mechanism = "unsupported"
      satisfied = false
      detail    = "workspace_geo accepts only us, and inference geos are only us and global"
    }
  }

  policy_violations = concat(
    contains(local.profile.allowed_data_classifications, var.ownership.data_classification) ? [] : [
      "workspace ${var.name}: data_classification ${var.ownership.data_classification} is not allowed in profile ${var.profile}; allowed: ${join(", ", local.profile.allowed_data_classifications)}"
    ],
    var.spend_limit != null && !var.spend_limit_api_enabled ? [
      "workspace ${var.name}: spend_limit is set but spend_limit_api_enabled is false; the cap would not be applied. Enable the API flag, or unset spend_limit and attest the console cap in external_controls.spend_cap. Unsetting a cap that Terraform already manages deletes the live limit unless a removed block with destroy = false is used"
    ] : [],
    var.profile == "sandbox" && contains(["prod", "production"], var.ownership.environment) ? [
      "workspace ${var.name}: environment ${var.ownership.environment} cannot use the sandbox profile"
    ] : [],
  )
}

module "requirements" {
  source = "../requirements"

  scope              = "workspace ${var.name}"
  catalog            = local.catalog
  required           = setunion(toset(local.profile.requirements), var.requirements)
  external_controls  = var.external_controls
  exceptions         = var.exceptions
  max_exception_days = var.max_exception_days
}

resource "terraform_data" "governance_gate" {
  input = module.requirements.report

  lifecycle {
    precondition {
      condition     = length(local.policy_violations) == 0 && length(module.requirements.violations) == 0
      error_message = "Governance requirements not met:\n- ${join("\n- ", concat(local.policy_violations, module.requirements.violations))}"
    }
  }
}

resource "anthropic_workspace" "this" {
  name                = var.name
  display_color       = var.display_color
  tags                = local.tags
  external_key_id     = var.external_key_id
  user_profile_id     = var.user_profile_id
  deletion_protection = local.deletion_protection

  data_residency = var.data_residency == null ? null : {
    workspace_geo          = var.data_residency.workspace_geo
    allowed_inference_geos = var.data_residency.allowed_inference_geos
    default_inference_geo  = var.data_residency.default_inference_geo
  }

  depends_on = [terraform_data.governance_gate]
}

resource "anthropic_beta_spend_limit" "this" {
  count = var.spend_limit != null && var.spend_limit_api_enabled ? 1 : 0

  amount = format("%d", var.spend_limit.amount_minor_units)
  period = var.spend_limit.period
  scope = {
    workspace = { workspace_id = anthropic_workspace.this.id }
  }
}

resource "anthropic_workspace_member" "this" {
  for_each = var.members

  workspace_id   = anthropic_workspace.this.id
  user_id        = each.key
  workspace_role = each.value
}

resource "anthropic_service_account" "this" {
  for_each = var.service_accounts

  name                = each.key
  description         = each.value.description
  organization_role   = "developer"
  deletion_protection = local.deletion_protection

  depends_on = [terraform_data.governance_gate]
}

resource "anthropic_workspace_service_account" "this" {
  for_each = var.service_accounts

  workspace_id       = anthropic_workspace.this.id
  service_account_id = anthropic_service_account.this[each.key].id
  workspace_role     = each.value.role
}

resource "anthropic_federation_rule" "this" {
  for_each = local.federated

  name                      = coalesce(each.value.federation.rule_name, each.key)
  description               = "Federation for service account ${each.key} in workspace ${var.name}"
  issuer_id                 = each.value.federation.issuer_id
  oauth_scope               = each.value.federation.oauth_scope
  token_lifetime_seconds    = each.value.federation.token_lifetime_seconds
  workspace_id              = anthropic_workspace.this.id
  applies_to_all_workspaces = false
  deletion_protection       = local.deletion_protection

  match = {
    audience       = each.value.federation.audience
    claims         = each.value.federation.claims
    subject_prefix = each.value.federation.subject_prefix
    condition      = each.value.federation.condition
  }

  target = {
    service_account = { service_account_id = anthropic_service_account.this[each.key].id }
  }

  depends_on = [anthropic_workspace_service_account.this]
}

data "anthropic_workspace_rate_limits" "this" {
  count = var.audit_rate_limits ? 1 : 0

  workspace_id      = anthropic_workspace.this.id
  include_inherited = true
}
