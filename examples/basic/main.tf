provider "anthropic" {
  organization_id = var.organization_id
}

module "anthropic_governance" {
  source = "../.."

  organization_external_controls = {
    org_spend_cap = {
      owner     = "finops"
      reference = "https://wiki.example.com/finops/anthropic-console-caps"
    }
  }

  workspaces = {
    support-bot-dev = {
      profile = "sandbox"
      ownership = {
        team                = "customer-support"
        owner               = "support-platform"
        cost_center         = "cc-3100"
        application         = "support-bot"
        environment         = "dev"
        data_classification = "internal"
      }
      external_controls = {
        spend_cap = {
          owner     = "support-platform"
          reference = "https://wiki.example.com/finops/anthropic-console-caps#support-bot-dev"
        }
      }
    }
  }
}
