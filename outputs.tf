output "workspaces" {
  description = "Workspace IDs, names and tags keyed by workspace key."
  value = {
    for k, w in module.workspace : k => {
      id   = w.id
      name = w.name
      tags = w.tags
    }
  }
}

output "service_accounts" {
  description = "Service accounts keyed by workspace key, then by name, with their federation rule IDs."
  value       = { for k, w in module.workspace : k => w.service_accounts }
}

output "federation_issuer_ids" {
  description = "Federation issuer IDs keyed by issuer name."
  value       = { for k, i in anthropic_federation_issuer.this : k => i.id }
}

output "telemetry_destination_ids" {
  description = "OpenTelemetry destination IDs keyed by destination key."
  value       = { for k, d in anthropic_beta_telemetry_destination.this : k => d.id }
}

output "cost_allocation" {
  description = "One allocation record per workspace for joining Usage and Cost Analytics API rows (grouped by workspace) to team, cost center, application, environment and owner."
  value       = { for k, w in module.workspace : k => w.cost_allocation }
}

output "governance_report" {
  description = "Control status for the organization and every workspace: enforced (native or terraform), attested_external or accepted_exception, with owner, evidence reference and expiry."
  value = {
    organization = module.organization_requirements.report
    workspaces   = { for k, w in module.workspace : k => w.governance_report }
  }
}

output "rate_limits" {
  description = "Rate limits per workspace for workspaces with audit_rate_limits = true."
  value       = { for k, w in module.workspace : k => w.rate_limits if w.rate_limits != null }
}

output "organization_spend_limit" {
  description = "Organization spend limit ID and `is_enabled`, or null when not managed here. `is_enabled` is false while extra usage is off for the organization."
  value = try({
    id         = anthropic_beta_spend_limit.organization[0].id
    is_enabled = anthropic_beta_spend_limit.organization[0].is_enabled
  }, null)
}

output "requirement_catalog" {
  description = "Every requirement key each scope accepts, with its mechanism, whether the scope requires it and whether the configuration satisfies it. `external` and `unsupported` keys are never satisfied by configuration; they need an attestation or an exception."
  value = {
    organization = {
      for k, c in local.organization_catalog : k => {
        mechanism = c.mechanism
        required  = contains(local.organization_required, k)
        satisfied = c.satisfied
      }
    }
    workspaces = { for k, w in module.workspace : k => w.requirement_catalog }
  }
}

output "expiring_exceptions" {
  description = "Active exceptions that expire within `exception_warning_days`: input address, owner and expires_on. Each one fails the plan after its date."
  value       = local.expiring_exceptions
}
