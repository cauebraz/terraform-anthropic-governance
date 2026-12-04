mock_provider "anthropic" {}

run "basic_example_passes_governance" {
  command = plan

  module {
    source = "./examples/basic"
  }

  variables {
    organization_id = "00000000-0000-0000-0000-000000000000"
  }

  assert {
    condition     = output.governance_report.workspaces["support-bot-dev"]["spend_cap"].status == "attested_external"
    error_message = "basic example must attest the console cap"
  }
}

run "enterprise_example_passes_governance" {
  command = plan

  module {
    source = "./examples/enterprise"
  }

  variables {
    organization_id           = "00000000-0000-0000-0000-000000000000"
    otel_authorization_header = "Bearer test"
  }

  assert {
    condition     = length(output.governance_report.workspaces) == 7
    error_message = "enterprise example must generate six application workspaces plus the research sandbox"
  }

  assert {
    condition     = output.governance_report.workspaces["contract-review-prod"]["workload_identity_federation"].status == "enforced"
    error_message = "strict workspaces must use federation"
  }

  assert {
    condition     = output.cost_allocation["support-bot-dev"].spend_limit.amount_minor_units == 200000
    error_message = "dev cap must be 10 percent of the prod cap"
  }
}

run "agent_sandbox_example_plans" {
  command = plan

  module {
    source = "./examples/agent-sandbox"
  }

  variables {
    organization_id     = "00000000-0000-0000-0000-000000000000"
    workspace_id        = "wrkspc_01example"
    ticketing_api_token = "test-token"
  }

  assert {
    condition     = module.support_agents.network_mode == "limited"
    error_message = "the agent sandbox example must keep limited egress"
  }
}
