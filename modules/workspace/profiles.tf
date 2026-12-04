locals {
  baseline_requirements = ["ownership_tags", "member_least_privilege", "spend_cap"]

  profiles = {
    sandbox = {
      requirements                  = local.baseline_requirements
      deletion_protection           = false
      max_workspace_admins          = 2
      allowed_service_account_roles = ["workspace_developer", "workspace_restricted_developer", "workspace_user"]
      max_token_lifetime_seconds    = 3600
      allow_subject_prefix_wildcard = true
      allowed_data_classifications  = ["public", "internal"]
    }
    standard = {
      requirements                  = local.baseline_requirements
      deletion_protection           = true
      max_workspace_admins          = 3
      allowed_service_account_roles = ["workspace_developer", "workspace_restricted_developer", "workspace_user"]
      max_token_lifetime_seconds    = 3600
      allow_subject_prefix_wildcard = true
      allowed_data_classifications  = ["public", "internal", "confidential"]
    }
    strict = {
      requirements                  = concat(local.baseline_requirements, ["inference_geo_restricted", "workload_identity_federation", "spend_alerts"])
      deletion_protection           = true
      max_workspace_admins          = 2
      allowed_service_account_roles = ["workspace_developer", "workspace_restricted_developer", "workspace_user"]
      max_token_lifetime_seconds    = 900
      allow_subject_prefix_wildcard = false
      allowed_data_classifications  = ["public", "internal", "confidential", "restricted"]
    }
  }

  profile = local.profiles[var.profile]
}
