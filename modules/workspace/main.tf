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
      detail    = "ownership fields are validated and written to workspace tags"
    }
    member_least_privilege = {
      mechanism = "terraform"
      satisfied = length(local.rbac_findings) == 0
      detail    = length(local.rbac_findings) == 0 ? "${length(var.members)} members and ${length(var.service_accounts)} service accounts declared here are within the ${var.profile} limits" : join("; ", local.rbac_findings)
      fix       = join("; ", local.rbac_findings)
    }
    spend_cap = {
      mechanism = var.spend_limit_api_enabled ? "native" : "external"
      satisfied = var.spend_limit != null
      detail    = var.spend_limit_api_enabled ? "workspace spend limit managed by Terraform" : "spend limit API not enabled; the cap is set outside Terraform"
      fix       = "set ${var.input_path}spend_limit = { amount_minor_units = <cap> }"
    }
    inference_geo_restricted = {
      mechanism = "native"
      satisfied = local.inference_geo_restricted
      detail    = "allowed_inference_geos excludes global and unrestricted"
      fix       = "set ${var.input_path}data_residency = { allowed_inference_geos = [\"us\"], default_inference_geo = \"us\" }"
    }
    cmek = {
      mechanism = "native"
      satisfied = var.external_key_id != null
      detail    = "workspace data is encrypted with a customer-managed key"
      fix       = "set ${var.input_path}external_key_id"
    }
    customer_user_profile = {
      mechanism = "native"
      satisfied = var.user_profile_id != null
      detail    = "every inference request must name the bound user profile"
      fix       = "set ${var.input_path}user_profile_id"
    }
    workload_identity_federation = {
      mechanism = "terraform"
      satisfied = length(local.unfederated) == 0
      detail    = length(local.unfederated) == 0 ? "all ${length(var.service_accounts)} service accounts declared here use federation" : "service accounts without federation: ${join(", ", local.unfederated)}"
      fix       = "add federation to ${var.input_path}service_accounts: ${join(", ", local.unfederated)}"
    }
    spend_alerts = {
      mechanism = "external"
      satisfied = false
      detail    = "no spend alert resource; use Console notifications or a FinOps tool"
    }
    rate_limit_isolation = {
      mechanism = "external"
      satisfied = false
      detail    = "rate-limit overrides are read-only in the provider; set them in the Console or the Rate Limits API"
    }
    api_key_lifecycle = {
      mechanism = "external"
      satisfied = false
      detail    = "Developer API keys are not a provider resource; manage them in the Console and the Admin API"
    }
    zero_data_retention = {
      mechanism = "external"
      satisfied = false
      detail    = "zero data retention is enabled by Anthropic per organization"
    }
    eu_data_residency = {
      mechanism = "unsupported"
      satisfied = false
      detail    = "workspace_geo accepts only us, and inference geos are only us and global"
    }
  }

  required = setunion(toset(local.profile.requirements), var.requirements)

  policy_violations = concat(
    contains(local.profile.allowed_data_classifications, var.ownership.data_classification) ? [] : [
      "workspace ${var.name}: data_classification ${var.ownership.data_classification} is not allowed in profile ${var.profile} (allowed: ${join(", ", local.profile.allowed_data_classifications)}). Set ${var.input_path}profile to one that allows it; do not lower the classification"
    ],
    var.spend_limit != null && !var.spend_limit_api_enabled ? [
      "workspace ${var.name}: spend_limit is set but spend_limit_api_enabled is false; the cap would not be applied. Set spend_limit_api_enabled = true if Anthropic enabled the API. Otherwise unset ${var.input_path}spend_limit and attest the cap in ${var.input_path}external_controls.spend_cap; if Terraform already manages this limit, that deletes the live limit unless a removed block with destroy = false is added"
    ] : [],
    var.profile == "sandbox" && contains(["prod", "production"], var.ownership.environment) ? [
      "workspace ${var.name}: environment ${var.ownership.environment} cannot use the sandbox profile. Set ${var.input_path}profile to standard or strict"
    ] : [],
  )
}

module "requirements" {
  source = "../requirements"

  scope                  = "workspace ${var.name}"
  catalog                = local.catalog
  required               = local.required
  external_controls      = var.external_controls
  exceptions             = var.exceptions
  max_exception_days     = var.max_exception_days
  exception_warning_days = var.exception_warning_days
  attestation_input      = "${var.input_path}external_controls"
  exception_input        = "${var.input_path}exceptions"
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
