variable "scope" {
  description = "Label used in violation messages, such as `workspace payments-prod` or `organization`."
  type        = string
}

variable "catalog" {
  nullable    = false
  description = "Controls this scope can evaluate. `mechanism` is `native` (Anthropic enforces it once configured), `terraform` (plan-time validation), `external` (enforced outside this module) or `unsupported` (no mechanism exists). `satisfied` is true when this configuration enables the control."
  type = map(object({
    mechanism = string
    satisfied = bool
    detail    = string
  }))

  validation {
    condition     = alltrue([for c in values(var.catalog) : contains(["native", "terraform", "external", "unsupported"], c.mechanism)])
    error_message = "Each catalog mechanism must be one of: native, terraform, external, unsupported."
  }
}

variable "required" {
  nullable    = false
  description = "Requirement keys this scope must meet."
  type        = set(string)
}

variable "external_controls" {
  nullable    = false
  description = "Attestations for requirements enforced outside Terraform, keyed by requirement. `reference` points to the evidence (runbook, ticket, console URL, policy ID)."
  type = map(object({
    owner     = string
    reference = string
  }))
  default = {}

  validation {
    condition     = alltrue([for c in values(var.external_controls) : trimspace(c.owner) != "" && trimspace(c.reference) != ""])
    error_message = "Each external control needs a non-empty owner and reference."
  }
}

variable "exceptions" {
  nullable    = false
  description = "Time-boxed risk acceptances, keyed by requirement. `expires_on` is a date in YYYY-MM-DD format."
  type = map(object({
    owner      = string
    reason     = string
    expires_on = string
  }))
  default = {}

  validation {
    condition = alltrue([
      for e in values(var.exceptions) :
      trimspace(e.owner) != "" && trimspace(e.reason) != "" && can(regex("^\\d{4}-\\d{2}-\\d{2}$", e.expires_on)) && can(formatdate("YYYY-MM-DD", "${e.expires_on}T00:00:00Z"))
    ])
    error_message = "Each exception needs a non-empty owner and reason, and expires_on as a valid YYYY-MM-DD date."
  }
}

variable "max_exception_days" {
  nullable    = false
  description = "Longest allowed exception horizon, in days from the plan time."
  type        = number
  default     = 180

  validation {
    condition     = var.max_exception_days >= 1 && var.max_exception_days <= 365 && floor(var.max_exception_days) == var.max_exception_days
    error_message = "max_exception_days must be a whole number between 1 and 365."
  }
}
