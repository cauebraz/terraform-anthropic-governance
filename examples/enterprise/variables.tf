variable "organization_id" {
  description = "Anthropic organization UUID."
  type        = string
}

variable "workspace_members" {
  description = "Workspace roles keyed by workspace key, then by user ID (user_...)."
  type        = map(map(string))
  default     = {}
}

variable "otel_authorization_header" {
  description = "Authorization header value for the OTLP collector. Supply it from the pipeline's secret store, never from a tfvars file."
  type        = string
  sensitive   = true
  ephemeral   = true
}
