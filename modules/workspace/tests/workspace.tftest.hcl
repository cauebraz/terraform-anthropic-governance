mock_provider "anthropic" {}

variables {
  name    = "payments-api-prod"
  profile = "standard"
  ownership = {
    team                = "payments"
    owner               = "payments-platform"
    cost_center         = "cc-1200"
    application         = "payments-api"
    environment         = "prod"
    data_classification = "confidential"
  }
  spend_limit_api_enabled = true
  spend_limit = {
    amount_minor_units = 250000
  }
}

run "standard_profile_plans_with_native_cap" {
  command = plan

  assert {
    condition     = anthropic_beta_spend_limit.this[0].amount == "250000"
    error_message = "spend limit amount must be the minor-unit integer as a string"
  }

  assert {
    condition     = anthropic_beta_spend_limit.this[0].period == "monthly"
    error_message = "spend limit period must default to monthly"
  }

  assert {
    condition     = anthropic_workspace.this.deletion_protection == true
    error_message = "standard profile must enable deletion protection"
  }

  assert {
    condition     = anthropic_workspace.this.tags["governance_profile"] == "standard" && anthropic_workspace.this.tags["managed_by"] == "terraform" && anthropic_workspace.this.tags["cost_center"] == "cc-1200"
    error_message = "governance tags must be written to the workspace"
  }

  assert {
    condition     = output.governance_report["spend_cap"].status == "enforced" && output.governance_report["spend_cap"].mechanism == "native"
    error_message = "spend_cap must be reported as natively enforced"
  }

  assert {
    condition     = output.governance_report["ownership_tags"].mechanism == "terraform"
    error_message = "ownership_tags must be reported as a Terraform validation"
  }
}

run "sandbox_defaults_to_no_deletion_protection" {
  command = plan

  variables {
    profile = "sandbox"
    ownership = {
      team                = "research"
      owner               = "research-leads"
      cost_center         = "cc-9000"
      application         = "prototypes"
      environment         = "sandbox"
      data_classification = "internal"
    }
  }

  assert {
    condition     = anthropic_workspace.this.deletion_protection == false
    error_message = "sandbox profile must default deletion protection to false"
  }
}

run "missing_spend_cap_fails_closed" {
  command = plan

  variables {
    spend_limit = null
  }

  expect_failures = [terraform_data.governance_gate]
}

run "console_cap_requires_attestation" {
  command = plan

  variables {
    spend_limit_api_enabled = false
    spend_limit             = null
    external_controls = {
      spend_cap = {
        owner     = "finops"
        reference = "https://wiki.example.com/runbooks/anthropic-console-caps"
      }
    }
  }

  assert {
    condition     = length(anthropic_beta_spend_limit.this) == 0
    error_message = "no spend limit resource may be planned when the API is not enabled"
  }

  assert {
    condition     = output.governance_report["spend_cap"].status == "attested_external" && output.governance_report["spend_cap"].owner == "finops"
    error_message = "spend_cap must be reported as attested by its external owner"
  }
}

run "cap_without_api_is_not_silently_dropped" {
  command = plan

  variables {
    spend_limit_api_enabled = false
    external_controls = {
      spend_cap = { owner = "finops", reference = "FIN-42" }
    }
  }

  expect_failures = [terraform_data.governance_gate]
}

run "strict_requires_geo" {
  command = plan

  variables {
    profile = "strict"
    external_controls = {
      spend_alerts = { owner = "finops", reference = "FIN-42" }
    }
  }

  expect_failures = [terraform_data.governance_gate]
}

run "strict_requires_alerts" {
  command = plan

  variables {
    profile = "strict"
    data_residency = {
      allowed_inference_geos = ["us"]
      default_inference_geo  = "us"
    }
  }

  expect_failures = [terraform_data.governance_gate]
}

run "global_geo_does_not_count_as_restricted" {
  command = plan

  variables {
    profile = "strict"
    data_residency = {
      allowed_inference_geos = ["us", "global"]
    }
    external_controls = {
      spend_alerts = { owner = "finops", reference = "FIN-42" }
    }
  }

  expect_failures = [terraform_data.governance_gate]
}

run "restricted_geo_needs_a_default" {
  command = plan

  variables {
    data_residency = {
      allowed_inference_geos = ["us"]
    }
  }

  expect_failures = [var.data_residency]
}

run "empty_geo_list_is_rejected" {
  command = plan

  variables {
    data_residency = {
      allowed_inference_geos = []
    }
  }

  expect_failures = [var.data_residency]
}

run "empty_key_id_is_rejected" {
  command = plan

  variables {
    external_key_id = ""
  }

  expect_failures = [var.external_key_id]
}

run "sandbox_profile_rejected_for_prod" {
  command = plan

  variables {
    profile = "sandbox"
    ownership = {
      team                = "payments"
      owner               = "payments-platform"
      cost_center         = "cc-1200"
      application         = "payments-api"
      environment         = "prod"
      data_classification = "internal"
    }
  }

  expect_failures = [terraform_data.governance_gate]
}

run "strict_passes_when_controls_are_present" {
  command = plan

  variables {
    profile = "strict"
    data_residency = {
      allowed_inference_geos = ["us"]
      default_inference_geo  = "us"
    }
    external_controls = {
      spend_alerts = {
        owner     = "finops"
        reference = "https://finops.example.com/alerts/payments-api-prod"
      }
    }
  }

  assert {
    condition     = output.governance_report["inference_geo_restricted"].status == "enforced"
    error_message = "restricted inference geos must satisfy inference_geo_restricted"
  }

  assert {
    condition     = output.governance_report["spend_alerts"].status == "attested_external"
    error_message = "spend_alerts must be attested"
  }
}

run "too_many_admins_fails" {
  command = plan

  variables {
    members = {
      user_01 = "workspace_admin"
      user_02 = "workspace_admin"
      user_03 = "workspace_admin"
      user_04 = "workspace_admin"
    }
  }

  expect_failures = [terraform_data.governance_gate]
}

run "active_exception_accepts_admin_overage" {
  command = plan

  variables {
    members = {
      user_01 = "workspace_admin"
      user_02 = "workspace_admin"
      user_03 = "workspace_admin"
      user_04 = "workspace_admin"
    }
    exceptions = {
      member_least_privilege = {
        owner      = "payments-platform"
        reason     = "on-call rotation migration"
        expires_on = formatdate("YYYY-MM-DD", timeadd(timestamp(), "720h"))
      }
    }
  }

  assert {
    condition     = output.governance_report["member_least_privilege"].status == "accepted_exception"
    error_message = "an active exception must be reported as accepted"
  }
}

run "expired_exception_fails" {
  command = plan

  variables {
    requirements = ["eu_data_residency"]
    exceptions = {
      eu_data_residency = {
        owner      = "privacy-office"
        reason     = "awaiting regional availability"
        expires_on = "2020-01-31"
      }
    }
  }

  expect_failures = [terraform_data.governance_gate]
}

run "excessive_exception_horizon_fails" {
  command = plan

  variables {
    requirements = ["eu_data_residency"]
    exceptions = {
      eu_data_residency = {
        owner      = "privacy-office"
        reason     = "awaiting regional availability"
        expires_on = "2099-01-31"
      }
    }
  }

  expect_failures = [terraform_data.governance_gate]
}

run "unsupported_requirement_fails_without_exception" {
  command = plan

  variables {
    requirements = ["eu_data_residency"]
  }

  expect_failures = [terraform_data.governance_gate]
}

run "unknown_requirement_fails" {
  command = plan

  variables {
    requirements = ["sso_everywhere"]
  }

  expect_failures = [terraform_data.governance_gate]
}

run "restricted_data_needs_strict_profile" {
  command = plan

  variables {
    ownership = {
      team                = "payments"
      owner               = "payments-platform"
      cost_center         = "cc-1200"
      application         = "payments-api"
      environment         = "prod"
      data_classification = "restricted"
    }
  }

  expect_failures = [terraform_data.governance_gate]
}

run "federation_rule_is_bound_to_one_workspace" {
  command = plan

  variables {
    service_accounts = {
      payments-ci = {
        description = "Deploys payments agents"
        federation = {
          issuer_id = "fdis_01exampleissuer"
          claims = {
            repository_id = "123456789"
            ref           = "refs/heads/main"
            event_name    = "push"
          }
        }
      }
    }
  }

  assert {
    condition     = anthropic_federation_rule.this["payments-ci"].applies_to_all_workspaces == false
    error_message = "federation rules must never apply to all workspaces"
  }

  assert {
    condition     = anthropic_federation_rule.this["payments-ci"].oauth_scope == "workspace:inference" && anthropic_federation_rule.this["payments-ci"].token_lifetime_seconds == 900
    error_message = "federation must default to the inference scope and a 900-second token"
  }

  assert {
    condition     = anthropic_service_account.this["payments-ci"].organization_role == "developer"
    error_message = "service accounts must never receive the admin organization role"
  }
}

run "audience_only_federation_is_rejected" {
  command = plan

  variables {
    service_accounts = {
      payments-ci = {
        federation = {
          issuer_id = "fdis_01exampleissuer"
          audience  = "https://api.anthropic.com"
        }
      }
    }
  }

  expect_failures = [var.service_accounts]
}

run "wildcard_only_subject_is_rejected" {
  command = plan

  variables {
    service_accounts = {
      payments-ci = {
        federation = {
          issuer_id      = "fdis_01exampleissuer"
          subject_prefix = "**"
        }
      }
    }
  }

  expect_failures = [var.service_accounts]
}

run "constant_true_condition_is_rejected" {
  command = plan

  variables {
    service_accounts = {
      payments-ci = {
        federation = {
          issuer_id = "fdis_01exampleissuer"
          condition = "true"
        }
      }
    }
  }

  expect_failures = [var.service_accounts]
}

run "wildcard_subject_needs_claims_or_condition" {
  command = plan

  variables {
    service_accounts = {
      payments-ci = {
        federation = {
          issuer_id      = "fdis_01exampleissuer"
          subject_prefix = "repo:example/payments:*"
        }
      }
    }
  }

  expect_failures = [var.service_accounts]
}

run "wildcard_subject_with_claims_passes_outside_strict" {
  command = plan

  variables {
    service_accounts = {
      payments-ci = {
        federation = {
          issuer_id      = "fdis_01exampleissuer"
          subject_prefix = "repo:example/payments:*"
          claims         = { event_name = "push", ref = "refs/heads/main" }
        }
      }
    }
  }

  assert {
    condition     = anthropic_federation_rule.this["payments-ci"].match.subject_prefix == "repo:example/payments:*"
    error_message = "a wildcard subject paired with claims must plan in the standard profile"
  }
}

run "fractional_token_lifetime_is_rejected" {
  command = plan

  variables {
    service_accounts = {
      payments-ci = {
        federation = {
          issuer_id              = "fdis_01exampleissuer"
          claims                 = { repository_id = "123456789" }
          token_lifetime_seconds = 900.5
        }
      }
    }
  }

  expect_failures = [var.service_accounts]
}

run "org_admin_scope_is_rejected" {
  command = plan

  variables {
    service_accounts = {
      payments-ci = {
        federation = {
          issuer_id   = "fdis_01exampleissuer"
          oauth_scope = "org:admin"
          claims      = { repository_id = "123456789" }
        }
      }
    }
  }

  expect_failures = [var.service_accounts]
}

run "strict_rejects_wildcard_subjects" {
  command = plan

  variables {
    profile = "strict"
    data_residency = {
      allowed_inference_geos = ["us"]
      default_inference_geo  = "us"
    }
    external_controls = {
      spend_alerts = { owner = "finops", reference = "FIN-42" }
    }
    service_accounts = {
      payments-ci = {
        federation = {
          issuer_id              = "fdis_01exampleissuer"
          subject_prefix         = "repo:example/payments:*"
          claims                 = { event_name = "push" }
          token_lifetime_seconds = 900
        }
      }
    }
  }

  expect_failures = [terraform_data.governance_gate]
}

run "strict_rejects_long_tokens" {
  command = plan

  variables {
    profile = "strict"
    data_residency = {
      allowed_inference_geos = ["us"]
      default_inference_geo  = "us"
    }
    external_controls = {
      spend_alerts = { owner = "finops", reference = "FIN-42" }
    }
    service_accounts = {
      payments-ci = {
        federation = {
          issuer_id              = "fdis_01exampleissuer"
          claims                 = { repository_id = "123456789" }
          token_lifetime_seconds = 3600
        }
      }
    }
  }

  expect_failures = [terraform_data.governance_gate]
}

run "member_keys_must_be_user_ids" {
  command = plan

  variables {
    members = {
      "someone@example.com" = "workspace_developer"
    }
  }

  expect_failures = [var.members]
}

run "requirement_catalog_lists_every_key" {
  command = plan

  assert {
    condition = join(",", keys(output.requirement_catalog)) == join(",", sort([
      "ownership_tags", "member_least_privilege", "spend_cap", "inference_geo_restricted", "cmek", "customer_user_profile",
      "workload_identity_federation", "spend_alerts", "rate_limit_isolation", "api_key_lifecycle", "zero_data_retention", "eu_data_residency",
    ]))
    error_message = "the catalog output must list the keys documented in docs/capability-matrix.md"
  }

  assert {
    condition     = output.requirement_catalog["spend_cap"].required && output.requirement_catalog["spend_cap"].mechanism == "native" && !output.requirement_catalog["cmek"].required
    error_message = "the catalog output must report mechanism and whether the profile requires each key"
  }
}
