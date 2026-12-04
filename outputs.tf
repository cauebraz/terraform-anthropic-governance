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
  description = "Organization spend limit ID and `is_enabled`, or null when Terraform does not manage it. `is_enabled` is false while extra usage is switched off for the organization; the amount is kept and applies again when it is switched back on."
  value = try({
    id         = anthropic_beta_spend_limit.organization[0].id
    is_enabled = anthropic_beta_spend_limit.organization[0].is_enabled
  }, null)
}
