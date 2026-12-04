provider "anthropic" {
  organization_id = var.organization_id
  workspace_id    = var.workspace_id
}

module "support_agents" {
  source = "../../modules/agent-environment"

  name        = "support-agents"
  description = "Customer support agents: ticketing API and internal knowledge base only"
  metadata = {
    team        = "customer-support"
    cost_center = "cc-3100"
  }

  network = {
    allowed_hosts     = ["api.ticketing.example.com", "kb.internal.example.com"]
    allow_mcp_servers = true
  }

  vault = {
    display_name = "support-agents"
  }
}

resource "anthropic_beta_vault_credential" "ticketing" {
  vault_id     = module.support_agents.vault_id
  display_name = "ticketing-api"

  auth = {
    environment_variable = {
      secret_name             = "TICKETING_API_TOKEN"
      secret_value_wo         = var.ticketing_api_token
      secret_value_wo_version = var.ticketing_api_token_version
      injection_location = {
        header = true
      }
      networking = {
        limited = {
          allowed_hosts = ["api.ticketing.example.com"]
        }
      }
    }
  }
}
