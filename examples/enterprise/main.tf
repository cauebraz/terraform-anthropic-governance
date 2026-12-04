provider "anthropic" {
  organization_id = var.organization_id
}

locals {
  environments = {
    dev = {
      profile        = "sandbox"
      cap_multiplier = 0.1
      classification = "internal"
    }
    staging = {
      profile        = "standard"
      cap_multiplier = 0.25
      classification = "confidential"
    }
    prod = {
      profile        = "strict"
      cap_multiplier = 1
      classification = "restricted"
    }
  }

  applications = {
    support-bot = {
      team                    = "customer-support"
      owner                   = "support-platform"
      cost_center             = "cc-3100"
      monthly_prod_cap_minor  = 2000000
      github_repository_id    = "100000001"
      github_repository_owner = "200000001"
    }
    contract-review = {
      team                    = "legal"
      owner                   = "legal-engineering"
      cost_center             = "cc-4100"
      monthly_prod_cap_minor  = 800000
      github_repository_id    = "100000002"
      github_repository_owner = "200000001"
    }
  }

  generated = merge([
    for app, a in local.applications : {
      for env, e in local.environments : "${app}-${env}" => {
        profile = e.profile
        ownership = {
          team                = a.team
          owner               = a.owner
          cost_center         = a.cost_center
          application         = app
          environment         = env
          data_classification = e.classification
        }
        data_residency = e.profile == "strict" ? {
          allowed_inference_geos = ["us"]
          default_inference_geo  = "us"
        } : null
        members = lookup(var.workspace_members, "${app}-${env}", {})
        spend_limit = {
          amount_minor_units = floor(a.monthly_prod_cap_minor * e.cap_multiplier)
        }
        external_controls = merge(
          e.profile == "strict" ? {
            spend_alerts = {
              owner     = "finops"
              reference = "https://finops.example.com/alerts/${app}-${env}"
            }
          } : {},
        )
        service_accounts = {
          "${app}-${env}-deploy" = {
            description = "Deploys ${app} agents to ${env} from GitHub Actions"
            role        = "workspace_developer"
            federation = {
              issuer      = "github-actions"
              oauth_scope = "workspace:developer"
              audience    = "https://api.anthropic.com"
              claims = {
                repository_id       = a.github_repository_id
                repository_owner_id = a.github_repository_owner
                environment         = env
                event_name          = "push"
              }
            }
          }
        }
      }
    }
  ]...)
}

module "anthropic_governance" {
  source = "../.."

  spend_limit_api_enabled = true

  organization_spend_limit = {
    amount_minor_units = 5000000
  }

  organization_requirements = ["audit_log_api", "telemetry_export", "admin_access_review"]

  organization_external_controls = {
    admin_access_review = {
      owner     = "security-engineering"
      reference = "https://wiki.example.com/security/access-reviews#anthropic"
    }
  }

  compliance_api = "enabled"

  federation_issuers = {
    github-actions = {
      issuer_url = "https://token.actions.githubusercontent.com"
    }
  }

  telemetry_destinations = {
    observability = {
      display_name       = "Central OTLP collector"
      endpoint_url       = "https://otel-gateway.example.com"
      workspaces         = { all = true }
      content_mode       = "metadata_only"
      headers_wo_version = 1
    }
  }

  telemetry_headers = {
    observability = {
      authorization = var.otel_authorization_header
    }
  }

  workspaces = merge(local.generated, {
    research-sandbox = {
      profile = "sandbox"
      ownership = {
        team                = "applied-research"
        owner               = "research-leads"
        cost_center         = "cc-9000"
        application         = "prototypes"
        environment         = "sandbox"
        data_classification = "internal"
      }
      spend_limit = {
        amount_minor_units = 50000
      }
    }
  })
}
