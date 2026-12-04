variable "name" {
  description = "Environment name."
  type        = string
}

variable "description" {
  description = "Environment description."
  type        = string
  default     = null
}

variable "metadata" {
  nullable    = false
  description = "Metadata such as owner and cost_center. Stored in Terraform state in plain text."
  type        = map(string)
  default     = {}
}

variable "network" {
  nullable    = false
  description = "Container egress. `limited` (default) allows only `allowed_hosts`, plus MCP servers and package registries when their flags are true. `unrestricted` requires `allow_unrestricted_network = true`."
  type = object({
    mode                   = optional(string, "limited")
    allowed_hosts          = optional(list(string), [])
    allow_mcp_servers      = optional(bool, false)
    allow_package_managers = optional(bool, false)
  })
  default = {}

  validation {
    condition     = contains(["limited", "unrestricted"], var.network.mode)
    error_message = "network.mode must be limited or unrestricted."
  }

  validation {
    condition = alltrue([
      for h in var.network.allowed_hosts : can(regex("^(\\*\\.[A-Za-z0-9-]+\\.)?[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+$", h)) && !can(regex("^\\*\\.[^.]+$", h))
    ])
    error_message = "allowed_hosts entries must be hostnames or wildcards over a registered domain such as *.example.com, without scheme, port or path. A bare * and a wildcard over a top-level domain are rejected."
  }

  validation {
    condition     = var.network.mode == "limited" || length(var.network.allowed_hosts) == 0
    error_message = "allowed_hosts applies only to limited networking."
  }
}

variable "allow_unrestricted_network" {
  nullable    = false
  description = "Confirms that the environment may reach any host. Required for network.mode = unrestricted."
  type        = bool
  default     = false
}

variable "packages" {
  description = "Packages installed in the container, by manager. Requires network.allow_package_managers = true. Setting this back to null does not uninstall packages: the API keeps the previous value when the argument is omitted."
  type = object({
    apt   = optional(list(string))
    cargo = optional(list(string))
    gem   = optional(list(string))
    go    = optional(list(string))
    npm   = optional(list(string))
    pip   = optional(list(string))
  })
  default = null
}

variable "vault" {
  description = "Creates an empty vault for this environment's agents. Credentials are added by the consumer with anthropic_beta_vault_credential and ephemeral variables."
  type = object({
    display_name = string
    metadata     = optional(map(string), {})
  })
  default = null
}

variable "deletion_protection" {
  nullable    = false
  description = "Deletion protection for the environment and vault."
  type        = bool
  default     = true
}
