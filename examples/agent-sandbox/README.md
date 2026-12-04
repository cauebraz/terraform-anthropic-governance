# agent-sandbox

A Managed Agents environment that can reach two hosts and MCP servers, plus a vault with one credential whose secret is substituted only into requests to the ticketing API.

The provider block pins `workspace_id`; the credential must act in that workspace, for example a federation profile from a `workspace:developer` rule created by the root module. `ticketing_api_token` is ephemeral and write-only. Increment `ticketing_api_token_version` after rotating it.
