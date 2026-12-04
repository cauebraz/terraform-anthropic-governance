output "environment_id" {
  description = "Environment ID (`env_...`) for sessions and deployments."
  value       = anthropic_beta_environment.this.id
}

output "vault_id" {
  description = "Vault ID (`vlt_...`), or null when no vault is created."
  value       = try(anthropic_beta_vault.this[0].id, null)
}

output "network_mode" {
  description = "Effective egress mode."
  value       = var.network.mode
}
