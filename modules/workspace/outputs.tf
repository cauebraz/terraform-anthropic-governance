output "id" {
  description = "Workspace ID (`wrkspc_...`)."
  value       = anthropic_workspace.this.id
}

output "name" {
  description = "Workspace display name."
  value       = anthropic_workspace.this.name
}

output "tags" {
  description = "Tags written to the workspace, including the governance tags."
  value       = local.tags
}

output "cost_allocation" {
  description = "Allocation record for joining Usage and Cost Analytics API rows (grouped by workspace) to the organization's ownership dimensions."
  value = {
    workspace_id        = anthropic_workspace.this.id
    workspace_name      = anthropic_workspace.this.name
    team                = var.ownership.team
    owner               = var.ownership.owner
    cost_center         = var.ownership.cost_center
    application         = var.ownership.application
    environment         = var.ownership.environment
    data_classification = var.ownership.data_classification
    governance_profile  = var.profile
    spend_limit = var.spend_limit == null ? null : {
      amount_minor_units = var.spend_limit.amount_minor_units
      period             = var.spend_limit.period
      enforced_by        = var.spend_limit_api_enabled ? "anthropic_beta_spend_limit" : "external"
    }
  }
}

output "service_accounts" {
  description = "Service accounts keyed by name, with their federation rule ID when federation is configured. Use `federation_rule_id` in the workload's federation profile."
  value = {
    for k, sa in anthropic_service_account.this : k => {
      id                 = sa.id
      workspace_role     = var.service_accounts[k].role
      federation_rule_id = try(anthropic_federation_rule.this[k].id, null)
    }
  }
}

output "spend_limit_id" {
  description = "Spend limit ID (`spl_...`), or null when the cap is not managed by Terraform."
  value       = try(anthropic_beta_spend_limit.this[0].id, null)
}

output "governance_report" {
  description = "Per-requirement result for this workspace: status, mechanism, detail, owner, reference and expires_on."
  value       = module.requirements.report
}

output "rate_limits" {
  description = "Workspace rate limits with their source (`workspace` override or inherited `organization`), when audit_rate_limits is true."
  value       = try(data.anthropic_workspace_rate_limits.this[0].items, null)
}

output "requirement_catalog" {
  description = "Every requirement key this workspace accepts, with its mechanism, whether this workspace requires it and whether the configuration satisfies it."
  value = {
    for k, c in local.catalog : k => {
      mechanism = c.mechanism
      required  = contains(local.required, k)
      satisfied = c.satisfied
    }
  }
}

output "expiring_exceptions" {
  description = "Active exceptions of this workspace that expire within `exception_warning_days`, keyed by requirement."
  value       = module.requirements.expiring_exceptions
}
