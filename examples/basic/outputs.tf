output "workspaces" {
  description = "Workspace IDs and tags."
  value       = module.anthropic_governance.workspaces
}

output "governance_report" {
  description = "Control status per scope."
  value       = module.anthropic_governance.governance_report
}
