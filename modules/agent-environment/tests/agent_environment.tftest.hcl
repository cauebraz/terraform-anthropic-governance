mock_provider "anthropic" {}

variables {
  name = "support-agents"
}

run "defaults_to_limited_egress_without_registries" {
  command = plan

  assert {
    condition     = anthropic_beta_environment.this.config.cloud.networking.limited != null && anthropic_beta_environment.this.config.cloud.networking.unrestricted == null
    error_message = "default networking must be limited"
  }

  assert {
    condition     = anthropic_beta_environment.this.config.cloud.networking.limited.allow_package_managers == false && anthropic_beta_environment.this.config.cloud.networking.limited.allow_mcp_servers == false
    error_message = "package registries and MCP egress must be off by default"
  }

  assert {
    condition     = anthropic_beta_environment.this.deletion_protection == true
    error_message = "deletion protection must default to true"
  }
}

run "unrestricted_requires_confirmation" {
  command = plan

  variables {
    network = { mode = "unrestricted" }
  }

  expect_failures = [anthropic_beta_environment.this]
}

run "unrestricted_with_confirmation" {
  command = plan

  variables {
    network                    = { mode = "unrestricted" }
    allow_unrestricted_network = true
  }

  assert {
    condition     = anthropic_beta_environment.this.config.cloud.networking.unrestricted != null
    error_message = "confirmed unrestricted networking must be planned"
  }
}

run "bare_wildcard_host_rejected" {
  command = plan

  variables {
    network = { allowed_hosts = ["*"] }
  }

  expect_failures = [var.network]
}

run "url_host_rejected" {
  command = plan

  variables {
    network = { allowed_hosts = ["https://api.example.com/v1"] }
  }

  expect_failures = [var.network]
}

run "packages_without_registry_egress_fail" {
  command = plan

  variables {
    packages = { pip = ["pandas==2.2.3"] }
  }

  expect_failures = [anthropic_beta_environment.this]
}

run "empty_packages_do_not_need_registry_egress" {
  command = plan

  variables {
    packages = { pip = [] }
  }

  assert {
    condition     = anthropic_beta_environment.this.config.cloud.networking.limited.allow_package_managers == false
    error_message = "an empty package list must not require package manager egress"
  }
}

run "tld_wildcard_host_rejected" {
  command = plan

  variables {
    network = { allowed_hosts = ["*.com"] }
  }

  expect_failures = [var.network]
}

run "packages_with_registry_egress" {
  command = plan

  variables {
    network  = { allowed_hosts = ["api.example.com", "*.internal.example.com"], allow_package_managers = true }
    packages = { pip = ["pandas==2.2.3"] }
    vault    = { display_name = "support-agents" }
  }

  assert {
    condition     = anthropic_beta_environment.this.config.cloud.packages.pip[0] == "pandas==2.2.3"
    error_message = "packages must be planned"
  }

  assert {
    condition     = length(anthropic_beta_vault.this) == 1
    error_message = "vault must be planned when requested"
  }
}
