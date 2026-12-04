locals {
  issuer_refs = distinct(flatten([
    for w in values(var.workspaces) : [for sa in values(w.service_accounts) : sa.federation.issuer if sa.federation != null]
  ]))

  unresolved_issuers = [
    for i in local.issuer_refs : i if !contains(keys(var.federation_issuers), i) && !startswith(i, "fdis_")
  ]

  telemetry_coverage = {
    for k, d in var.telemetry_destinations : k => (
      d.workspaces.all ? setsubtract(keys(var.workspaces), d.workspaces.exclude) : d.workspaces.include
    )
  }

  telemetry_unknown_keys = {
    for k, d in var.telemetry_destinations : k => setsubtract(setunion(d.workspaces.include, d.workspaces.exclude), keys(var.workspaces))
  }

  content_on_restricted = {
    for k, d in var.telemetry_destinations : k => [
      for w in local.telemetry_coverage[k] : w if try(var.workspaces[w].ownership.data_classification, "") == "restricted"
    ] if d.content_mode == "content"
  }

  telemetry_uncovered = setsubtract(keys(var.workspaces), flatten([
    for k, d in var.telemetry_destinations : tolist(local.telemetry_coverage[k]) if d.enabled
  ]))

  telemetry_enabled_count = length([for d in values(var.telemetry_destinations) : d if d.enabled])

  organization_catalog = {
    org_spend_cap = {
      mechanism = var.spend_limit_api_enabled ? "native" : "external"
      satisfied = var.organization_spend_limit != null
      detail    = var.spend_limit_api_enabled ? "organization spend limit managed by Terraform" : "spend limit API not enabled; the cap is set in the Claude Console"
      fix       = "set organization_spend_limit = { amount_minor_units = <cap> }"
    }
    audit_log_api = {
      mechanism = "native"
      satisfied = var.compliance_api == "enabled"
      detail    = "the Compliance API is enabled"
      fix       = "set compliance_api = \"enabled\""
    }
    telemetry_export = {
      mechanism = "native"
      satisfied = local.telemetry_enabled_count > 0 && length(local.telemetry_uncovered) == 0
      detail    = local.telemetry_enabled_count > 0 && length(local.telemetry_uncovered) == 0 ? "every workspace declared here is covered by an enabled destination" : "workspaces without an enabled destination: ${local.telemetry_enabled_count == 0 ? "all" : join(", ", sort(tolist(local.telemetry_uncovered)))}"
      fix       = "add or extend telemetry_destinations so that an enabled destination covers every workspace"
    }
    admin_access_review = {
      mechanism = "external"
      satisfied = false
      detail    = "organization admins, Admin API keys and org:admin federation rules are managed outside this module"
    }
    sso_enforcement = {
      mechanism = "external"
      satisfied = false
      detail    = "SSO and SCIM are configured in the Console and the identity provider"
    }
  }

  expiring_exceptions = concat(
    [for r, e in module.organization_requirements.expiring_exceptions : merge(e, { input = "organization_exceptions.${r}" })],
    flatten([for k, w in module.workspace : [for r, e in w.expiring_exceptions : merge(e, { input = "workspaces[\"${k}\"].exceptions.${r}" })]]),
  )

  organization_required = setunion(["org_spend_cap"], var.organization_requirements)

  organization_policy_violations = concat(
    var.organization_spend_limit != null && !var.spend_limit_api_enabled ? [
      "organization: organization_spend_limit is set but spend_limit_api_enabled is false; the cap would not be applied. Set spend_limit_api_enabled = true if Anthropic enabled the API. Otherwise unset organization_spend_limit and attest the cap in organization_external_controls.org_spend_cap; if Terraform already manages this limit, that deletes the live limit unless a removed block with destroy = false is added"
    ] : [],
    [for i in local.unresolved_issuers : "organization: federation issuer '${i}' is neither a federation_issuers key nor an issuer ID (fdis_...). Add it to federation_issuers or use the issuer ID"],
    [for k, s in local.telemetry_unknown_keys : "organization: telemetry destination '${k}' references unknown workspace keys: ${join(", ", sort(tolist(s)))}" if length(s) > 0],
    [for k, s in local.content_on_restricted : "organization: telemetry destination '${k}' exports content from restricted workspaces: ${join(", ", sort(s))}" if length(s) > 0],
  )
}

module "organization_requirements" {
  source = "./modules/requirements"

  scope                  = "organization"
  catalog                = local.organization_catalog
  required               = local.organization_required
  external_controls      = var.organization_external_controls
  exceptions             = var.organization_exceptions
  max_exception_days     = var.max_exception_days
  exception_warning_days = var.exception_warning_days
  attestation_input      = "organization_external_controls"
  exception_input        = "organization_exceptions"
}

resource "terraform_data" "governance_gate" {
  input = module.organization_requirements.report

  lifecycle {
    precondition {
      condition     = length(local.organization_policy_violations) == 0 && length(module.organization_requirements.violations) == 0
      error_message = "Governance requirements not met:\n- ${join("\n- ", concat(local.organization_policy_violations, module.organization_requirements.violations))}"
    }
  }
}

resource "anthropic_federation_issuer" "this" {
  for_each = var.federation_issuers

  name                     = each.key
  issuer_url               = each.value.issuer_url
  max_jwt_lifetime_seconds = each.value.max_jwt_lifetime_seconds
  check_jti                = true
  deletion_protection      = each.value.deletion_protection

  jwks = each.value.jwks == null ? null : {
    discovery = each.value.jwks.explicit_url != null ? null : {
      discovery_base = each.value.jwks.discovery_base
      ca_cert_pem    = each.value.jwks.ca_cert_pem
    }
    explicit_url = each.value.jwks.explicit_url == null ? null : {
      url         = each.value.jwks.explicit_url
      ca_cert_pem = each.value.jwks.ca_cert_pem
    }
    inline = null
  }

  depends_on = [terraform_data.governance_gate]
}

module "workspace" {
  source   = "./modules/workspace"
  for_each = var.workspaces

  name                    = coalesce(each.value.name, each.key)
  input_path              = "workspaces[\"${each.key}\"]."
  profile                 = coalesce(each.value.profile, var.default_profile)
  ownership               = each.value.ownership
  extra_tags              = each.value.extra_tags
  display_color           = each.value.display_color
  data_residency          = each.value.data_residency
  external_key_id         = each.value.external_key_id
  user_profile_id         = each.value.user_profile_id
  deletion_protection     = each.value.deletion_protection
  members                 = each.value.members
  spend_limit             = each.value.spend_limit
  spend_limit_api_enabled = var.spend_limit_api_enabled
  requirements            = each.value.requirements
  external_controls       = each.value.external_controls
  exceptions              = each.value.exceptions
  max_exception_days      = var.max_exception_days
  exception_warning_days  = var.exception_warning_days
  audit_rate_limits       = each.value.audit_rate_limits

  depends_on = [terraform_data.governance_gate]

  service_accounts = {
    for k, sa in each.value.service_accounts : k => {
      description = sa.description
      role        = sa.role
      federation = sa.federation == null ? null : {
        issuer_id              = contains(keys(var.federation_issuers), sa.federation.issuer) ? anthropic_federation_issuer.this[sa.federation.issuer].id : sa.federation.issuer
        rule_name              = sa.federation.rule_name
        oauth_scope            = sa.federation.oauth_scope
        audience               = sa.federation.audience
        claims                 = sa.federation.claims
        subject_prefix         = sa.federation.subject_prefix
        condition              = sa.federation.condition
        token_lifetime_seconds = sa.federation.token_lifetime_seconds
      }
    }
  }
}

resource "anthropic_beta_spend_limit" "organization" {
  count = var.organization_spend_limit != null && var.spend_limit_api_enabled ? 1 : 0

  amount = format("%d", var.organization_spend_limit.amount_minor_units)
  period = var.organization_spend_limit.period
  scope = {
    organization = {}
  }

  depends_on = [terraform_data.governance_gate]
}

resource "anthropic_compliance_settings" "this" {
  count = var.compliance_api == null ? 0 : 1

  state = var.compliance_api

  depends_on = [terraform_data.governance_gate]
}

resource "anthropic_beta_telemetry_destination" "this" {
  for_each = var.telemetry_destinations

  endpoint_url       = each.value.endpoint_url
  display_name       = each.value.display_name
  headers_wo         = lookup(var.telemetry_headers, each.key, null)
  headers_wo_version = each.value.headers_wo_version

  workspaces = {
    all = each.value.workspaces.all && length(each.value.workspaces.exclude) == 0 ? {} : null
    exclude = each.value.workspaces.all && length(each.value.workspaces.exclude) > 0 ? {
      workspace_ids = [for k in each.value.workspaces.exclude : module.workspace[k].id]
    } : null
    include = each.value.workspaces.all ? null : {
      workspace_ids = [for k in each.value.workspaces.include : module.workspace[k].id]
    }
  }

  traces = {
    enabled           = each.value.enabled
    content_mode      = each.value.content_mode
    max_content_bytes = each.value.max_content_bytes
    endpoint_url      = each.value.traces_endpoint_url
  }

  depends_on = [terraform_data.governance_gate]
}

check "exceptions_expiring" {
  assert {
    condition     = length(local.expiring_exceptions) == 0
    error_message = "Exceptions expire within ${var.exception_warning_days} days and will then fail the plan. Resolve the requirement, or have each owner renew:\n- ${join("\n- ", [for e in local.expiring_exceptions : "${e.input} (owner ${e.owner}, expires ${e.expires_on})"])}"
  }
}
