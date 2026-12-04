output "workspaces" {
  description = "Workspace IDs and tags."
  value       = module.anthropic_governance.workspaces
}

output "service_accounts" {
  description = "Service accounts and federation rule IDs for the deploy pipelines."
  value       = module.anthropic_governance.service_accounts
}

output "cost_allocation" {
  description = "Allocation records for the FinOps platform."
  value       = module.anthropic_governance.cost_allocation
}

output "governance_report" {
  description = "Control status per scope."
  value       = module.anthropic_governance.governance_report
}
