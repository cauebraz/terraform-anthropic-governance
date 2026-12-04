mock_provider "anthropic" {}

variables {
  organization_external_controls = {
    org_spend_cap = {
      owner     = "finops"
      reference = "https://wiki.example.com/runbooks/anthropic-console-caps"
    }
  }

  federation_issuers = {
    github-actions = {
      issuer_url = "https://token.actions.githubusercontent.com"
    }
  }

  workspaces = {
    support-bot-prod = {
      ownership = {
        team                = "customer-support"
        owner               = "support-platform"
        cost_center         = "cc-3100"
        application         = "support-bot"
        environment         = "prod"
        data_classification = "confidential"
      }
      external_controls = {
        spend_cap = { owner = "finops", reference = "FIN-101" }
      }
      service_accounts = {
        support-bot-deploy = {
          federation = {
            issuer = "github-actions"
            claims = {
              repository_id = "123456789"
              ref           = "refs/heads/main"
              event_name    = "push"
            }
          }
        }
      }
    }
    legal-review-prod = {
      profile = "strict"
      ownership = {
        team                = "legal"
        owner               = "legal-engineering"
        cost_center         = "cc-4100"
        application         = "contract-review"
        environment         = "prod"
        data_classification = "restricted"
      }
      data_residency = {
        allowed_inference_geos = ["us"]
        default_inference_geo  = "us"
      }
      external_controls = {
        spend_cap    = { owner = "finops", reference = "FIN-102" }
        spend_alerts = { owner = "finops", reference = "FIN-103" }
      }
    }
  }
}

run "organization_plans_with_attested_console_caps" {
  command = plan

  assert {
    condition     = length(anthropic_beta_spend_limit.organization) == 0
    error_message = "no organization spend limit may be planned while the API flag is off"
  }

  assert {
    condition     = anthropic_federation_issuer.this["github-actions"].check_jti == true
    error_message = "issuers must enforce JTI replay protection"
  }

  assert {
    condition     = output.governance_report.organization["org_spend_cap"].status == "attested_external"
    error_message = "org_spend_cap must be attested"
  }

  assert {
    condition     = output.governance_report.workspaces["legal-review-prod"]["inference_geo_restricted"].status == "enforced"
    error_message = "strict workspace must report inference_geo_restricted as enforced"
  }

  assert {
    condition     = output.cost_allocation["support-bot-prod"].cost_center == "cc-3100" && output.cost_allocation["support-bot-prod"].spend_limit == null
    error_message = "cost allocation must carry ownership dimensions"
  }

  assert {
    condition     = module.workspace["legal-review-prod"].name == "legal-review-prod"
    error_message = "workspace name must default to its key"
  }
}

run "native_organization_cap" {
  command = plan

  variables {
    spend_limit_api_enabled        = true
    organization_external_controls = {}
    organization_spend_limit = {
      amount_minor_units = 5000000
    }
    workspaces = {}
  }

  assert {
    condition     = anthropic_beta_spend_limit.organization[0].amount == "5000000" && anthropic_beta_spend_limit.organization[0].scope.organization != null
    error_message = "organization cap must be planned with organization scope"
  }

  assert {
    condition     = output.governance_report.organization["org_spend_cap"].status == "enforced"
    error_message = "native org cap must be reported as enforced"
  }
}

run "missing_org_cap_fails_closed" {
  command = plan

  variables {
    organization_external_controls = {}
    workspaces                     = {}
  }

  expect_failures = [terraform_data.governance_gate]
}

run "org_cap_without_api_fails" {
  command = plan

  variables {
    workspaces = {}
    organization_spend_limit = {
      amount_minor_units = 5000000
    }
  }

  expect_failures = [terraform_data.governance_gate]
}

run "audit_log_requirement_needs_compliance_api" {
  command = plan

  variables {
    workspaces                = {}
    organization_requirements = ["org_spend_cap", "audit_log_api"]
  }

  expect_failures = [terraform_data.governance_gate]
}

run "audit_log_requirement_met" {
  command = plan

  variables {
    workspaces                = {}
    organization_requirements = ["org_spend_cap", "audit_log_api"]
    compliance_api            = "enabled"
  }

  assert {
    condition     = anthropic_compliance_settings.this[0].state == "enabled"
    error_message = "compliance API must be enabled"
  }
}

run "content_export_from_restricted_workspace_fails" {
  command = plan

  variables {
    telemetry_destinations = {
      siem = {
        endpoint_url         = "https://otel.example.com"
        workspaces           = { include = ["support-bot-prod", "legal-review-prod"] }
        content_mode         = "content"
        allow_content_export = true
      }
    }
  }

  expect_failures = [terraform_data.governance_gate]
}

run "content_export_to_all_workspaces_is_rejected" {
  command = plan

  variables {
    telemetry_destinations = {
      siem = {
        endpoint_url         = "https://otel.example.com"
        workspaces           = { all = true, exclude = ["legal-review-prod"] }
        content_mode         = "content"
        allow_content_export = true
      }
    }
  }

  expect_failures = [var.telemetry_destinations]
}

run "content_export_from_listed_workspace_passes" {
  command = plan

  variables {
    telemetry_destinations = {
      siem = {
        endpoint_url         = "https://otel.example.com"
        workspaces           = { include = ["support-bot-prod"] }
        content_mode         = "content"
        allow_content_export = true
      }
    }
  }

  assert {
    condition     = anthropic_beta_telemetry_destination.this["siem"].traces.content_mode == "content" && anthropic_beta_telemetry_destination.this["siem"].workspaces.all == null && length(anthropic_beta_telemetry_destination.this["siem"].workspaces.include.workspace_ids) == 1
    error_message = "content export must be sent as an include list of one workspace"
  }
}

run "exclude_selector_is_not_sent_as_all" {
  command = plan

  variables {
    telemetry_destinations = {
      siem = {
        endpoint_url = "https://otel.example.com"
        workspaces   = { all = true, exclude = ["legal-review-prod"] }
      }
    }
  }

  assert {
    condition     = anthropic_beta_telemetry_destination.this["siem"].workspaces.all == null && length(anthropic_beta_telemetry_destination.this["siem"].workspaces.exclude.workspace_ids) == 1
    error_message = "an exclude selector must be sent as exclude with one workspace, not as all"
  }
}

run "telemetry_export_requires_every_workspace_covered" {
  command = plan

  variables {
    organization_requirements = ["telemetry_export"]
    telemetry_destinations = {
      siem = {
        endpoint_url = "https://otel.example.com"
        workspaces   = { include = ["support-bot-prod"] }
      }
    }
  }

  expect_failures = [terraform_data.governance_gate]
}

run "telemetry_export_met_with_full_coverage" {
  command = plan

  variables {
    organization_requirements = ["telemetry_export"]
    telemetry_destinations = {
      siem = {
        endpoint_url = "https://otel.example.com"
        workspaces   = { all = true }
      }
    }
  }

  assert {
    condition     = output.governance_report.organization["telemetry_export"].status == "enforced"
    error_message = "telemetry_export must be enforced when every workspace is covered"
  }
}

run "org_baseline_cannot_be_removed" {
  command = plan

  variables {
    organization_requirements      = []
    organization_external_controls = {}
  }

  expect_failures = [terraform_data.governance_gate]
}

run "telemetry_endpoint_with_ip_is_rejected" {
  command = plan

  variables {
    telemetry_destinations = {
      siem = {
        endpoint_url = "https://10.0.0.1/v1/traces"
        workspaces   = { all = true }
      }
    }
  }

  expect_failures = [var.telemetry_destinations]
}

run "duplicate_rule_names_rejected" {
  command = plan

  variables {
    workspaces = {
      a = {
        ownership = {
          team                = "t"
          owner               = "o"
          cost_center         = "c"
          application         = "a"
          environment         = "dev"
          data_classification = "internal"
        }
        external_controls = {
          spend_cap = { owner = "finops", reference = "FIN-1" }
        }
        service_accounts = {
          sa-one = { federation = { issuer = "github-actions", rule_name = "shared", claims = { repository_id = "1" } } }
          sa-two = { federation = { issuer = "github-actions", rule_name = "shared", claims = { repository_id = "2" } } }
        }
      }
    }
  }

  expect_failures = [var.workspaces]
}

run "metadata_only_is_the_default" {
  command = plan

  variables {
    telemetry_destinations = {
      siem = {
        endpoint_url = "https://otel.example.com"
        workspaces   = { include = ["support-bot-prod"] }
      }
    }
  }

  assert {
    condition     = anthropic_beta_telemetry_destination.this["siem"].traces.content_mode == "metadata_only"
    error_message = "telemetry must default to metadata_only"
  }
}

run "content_export_needs_confirmation" {
  command = plan

  variables {
    telemetry_destinations = {
      siem = {
        endpoint_url = "https://otel.example.com"
        workspaces   = { include = ["support-bot-prod"] }
        content_mode = "content"
      }
    }
  }

  expect_failures = [var.telemetry_destinations]
}

run "telemetry_unknown_workspace_fails" {
  command = plan

  variables {
    telemetry_destinations = {
      siem = {
        endpoint_url = "https://otel.example.com"
        workspaces   = { include = ["does-not-exist"] }
      }
    }
  }

  expect_failures = [terraform_data.governance_gate]
}

run "unresolved_issuer_fails" {
  command = plan

  variables {
    workspaces = {
      support-bot-prod = {
        ownership = {
          team                = "customer-support"
          owner               = "support-platform"
          cost_center         = "cc-3100"
          application         = "support-bot"
          environment         = "prod"
          data_classification = "internal"
        }
        external_controls = {
          spend_cap = { owner = "finops", reference = "FIN-101" }
        }
        service_accounts = {
          support-bot-deploy = {
            federation = {
              issuer = "gitlab"
              claims = { project_id = "42" }
            }
          }
        }
      }
    }
  }

  expect_failures = [terraform_data.governance_gate]
}

run "duplicate_service_account_names_rejected" {
  command = plan

  variables {
    workspaces = {
      a = {
        ownership = {
          team                = "t"
          owner               = "o"
          cost_center         = "c"
          application         = "a"
          environment         = "dev"
          data_classification = "internal"
        }
        service_accounts = { shared-ci = {} }
      }
      b = {
        ownership = {
          team                = "t"
          owner               = "o"
          cost_center         = "c"
          application         = "b"
          environment         = "dev"
          data_classification = "internal"
        }
        service_accounts = { shared-ci = {} }
      }
    }
  }

  expect_failures = [var.workspaces]
}

run "requirement_catalog_lists_organization_keys" {
  command = plan

  assert {
    condition     = join(",", keys(output.requirement_catalog.organization)) == join(",", sort(["org_spend_cap", "audit_log_api", "telemetry_export", "admin_access_review", "sso_enforcement"]))
    error_message = "the catalog output must list the organization keys documented in docs/capability-matrix.md"
  }

  assert {
    condition     = output.requirement_catalog.organization["org_spend_cap"].required && output.requirement_catalog.workspaces["legal-review-prod"]["spend_alerts"].required
    error_message = "the catalog output must mark the baseline and the profile requirements as required"
  }
}

run "expiring_exception_warns_with_its_input" {
  command = plan

  variables {
    organization_requirements = ["sso_enforcement"]
    organization_exceptions = {
      sso_enforcement = { owner = "identity", reason = "IdP migration", expires_on = formatdate("YYYY-MM-DD", timeadd(timestamp(), "240h")) }
    }
  }

  expect_failures = [check.exceptions_expiring]
}

run "distant_exception_does_not_warn" {
  command = plan

  variables {
    organization_requirements = ["sso_enforcement"]
    organization_exceptions = {
      sso_enforcement = { owner = "identity", reason = "IdP migration", expires_on = formatdate("YYYY-MM-DD", timeadd(timestamp(), "2400h")) }
    }
  }

  assert {
    condition     = length(output.expiring_exceptions) == 0 && output.governance_report.organization["sso_enforcement"].status == "accepted_exception"
    error_message = "an exception outside the warning window must be accepted without a warning"
  }
}
