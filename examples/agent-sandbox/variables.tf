variable "organization_id" {
  description = "Anthropic organization UUID."
  type        = string
}

variable "workspace_id" {
  description = "Workspace (wrkspc_...) the agents run in. The credential must act in this workspace, for example a federation profile with workspace:developer."
  type        = string
}

variable "ticketing_api_token" {
  description = "Ticketing API token. Write-only: never stored in state or plans."
  type        = string
  sensitive   = true
  ephemeral   = true
}

variable "ticketing_api_token_version" {
  description = "Increment after rotating ticketing_api_token so Terraform sends the new value."
  type        = number
  default     = 1
}
