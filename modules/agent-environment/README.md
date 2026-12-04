# agent-environment

Claude Managed Agents environment with limited container egress by default, and an optional empty vault for agent credentials.

Managed Agents resources need a credential that acts in one workspace (a federation profile with `workspace:developer`, a login, or a workspace-scoped Developer API key). An Admin API key does not work. Apply this module from the product team's state, not from the organization state.

Defaults:

- `network.mode = "limited"` with no hosts, no MCP server egress and no package registries.
- `unrestricted` networking requires `allow_unrestricted_network = true`.
- `allowed_hosts` accepts hostnames and `*.domain` wildcards only.
- Packages require `allow_package_managers = true`.
- Deletion protection on.

Add credentials with `anthropic_beta_vault_credential` in the calling configuration, with secrets from `ephemeral = true` variables and `networking.limited.allowed_hosts` set on each credential. See [examples/agent-sandbox](../../examples/agent-sandbox).

Tool permission policies (`always_ask`, `always_allow`, `auto`) are set on `anthropic_beta_agent`, which this module does not wrap. Prefer `always_ask` for tools that write outside the container.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.11.0 |
| anthropic | >= 0.1.0, < 0.2.0 |

## Providers

| Name | Version |
| ---- | ------- |
| anthropic | >= 0.1.0, < 0.2.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [anthropic_beta_environment.this](https://registry.terraform.io/providers/anthropics/anthropic/latest/docs/resources/beta_environment) | resource |
| [anthropic_beta_vault.this](https://registry.terraform.io/providers/anthropics/anthropic/latest/docs/resources/beta_vault) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| name | Environment name. | `string` | n/a | yes |
| allow_unrestricted_network | Confirms that the environment may reach any host. Required for network.mode = unrestricted. | `bool` | `false` | no |
| deletion_protection | Deletion protection for the environment and vault. | `bool` | `true` | no |
| description | Environment description. | `string` | `null` | no |
| metadata | Metadata such as owner and cost_center. Stored in Terraform state in plain text. | `map(string)` | `{}` | no |
| network | Container egress. `limited` (default) allows only `allowed_hosts`, plus MCP servers and package registries when their flags are true. `unrestricted` requires `allow_unrestricted_network = true`. | ```object({ mode = optional(string, "limited") allowed_hosts = optional(list(string), []) allow_mcp_servers = optional(bool, false) allow_package_managers = optional(bool, false) })``` | `{}` | no |
| packages | Packages installed in the container, by manager. Requires network.allow_package_managers = true. Setting this back to null does not uninstall packages: the API keeps the previous value when the argument is omitted. | ```object({ apt = optional(list(string)) cargo = optional(list(string)) gem = optional(list(string)) go = optional(list(string)) npm = optional(list(string)) pip = optional(list(string)) })``` | `null` | no |
| vault | Creates an empty vault for this environment's agents. Credentials are added by the consumer with anthropic_beta_vault_credential and ephemeral variables. | ```object({ display_name = string metadata = optional(map(string), {}) })``` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| environment_id | Environment ID (`env_...`) for sessions and deployments. |
| network_mode | Effective egress mode. |
| vault_id | Vault ID (`vlt_...`), or null when no vault is created. |
<!-- END_TF_DOCS -->
