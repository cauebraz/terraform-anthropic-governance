output "environment_id" {
  description = "Environment for sessions and deployments."
  value       = module.support_agents.environment_id
}

output "vault_id" {
  description = "Vault holding the agents' credentials."
  value       = module.support_agents.vault_id
}
