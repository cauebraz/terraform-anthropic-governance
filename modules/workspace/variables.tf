variable "name" {
  description = "Workspace display name. Renaming updates the workspace in place."
  type        = string

  validation {
    condition     = trimspace(var.name) != ""
    error_message = "name must not be empty."
  }
}

variable "profile" {
  nullable    = false
  description = "Governance profile: `sandbox`, `standard` or `strict`. See docs/governance-profiles.md."
  type        = string
  default     = "standard"

  validation {
    condition     = contains(["sandbox", "standard", "strict"], var.profile)
    error_message = "profile must be one of: sandbox, standard, strict."
  }
}

variable "ownership" {
  description = "Accountability metadata written to workspace tags and the cost allocation output. `owner` should be a team alias or group, not a personal email."
  type = object({
    team                = string
    owner               = string
    cost_center         = string
    application         = string
    environment         = string
    data_classification = string
  })

  validation {
    condition = alltrue([
      for k in ["team", "owner", "cost_center", "application", "environment"] : trimspace(var.ownership[k]) != ""
    ])
    error_message = "ownership.team, owner, cost_center, application and environment must not be empty."
  }

  validation {
    condition     = contains(["public", "internal", "confidential", "restricted"], var.ownership.data_classification)
    error_message = "ownership.data_classification must be one of: public, internal, confidential, restricted."
  }

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.ownership.environment))
    error_message = "ownership.environment must be lowercase letters, digits and hyphens."
  }
}

variable "extra_tags" {
  nullable    = false
  description = "Additional workspace tags. Keys must not start with `anthropic` and must not override the governance tags."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for k in keys(var.extra_tags) : !startswith(lower(k), "anthropic")])
    error_message = "extra_tags keys must not start with 'anthropic' (reserved by the API)."
  }

  validation {
    condition     = length(setintersection(keys(var.extra_tags), ["team", "owner", "cost_center", "application", "environment", "data_classification", "governance_profile", "managed_by"])) == 0
    error_message = "extra_tags must not set governance tag keys: team, owner, cost_center, application, environment, data_classification, governance_profile, managed_by."
  }
}

variable "display_color" {
  description = "Hex color shown in the Claude Console."
  type        = string
  default     = null

  validation {
    condition     = var.display_color == null || can(regex("^#[0-9A-Fa-f]{6}$", var.display_color))
    error_message = "display_color must be a hex color such as #6C5BB9."
  }
}

variable "data_residency" {
  description = "Inference geography controls. `allowed_inference_geos = null` keeps the API default (`unrestricted`). `workspace_geo` is immutable after creation."
  type = object({
    workspace_geo          = optional(string)
    allowed_inference_geos = optional(list(string))
    default_inference_geo  = optional(string)
  })
  default = null

  validation {
    condition = (
      var.data_residency == null ? true :
      var.data_residency.allowed_inference_geos == null || var.data_residency.default_inference_geo == null ? true :
      contains(var.data_residency.allowed_inference_geos, "unrestricted") || contains(var.data_residency.allowed_inference_geos, var.data_residency.default_inference_geo)
    )
    error_message = "data_residency.default_inference_geo must be a member of allowed_inference_geos."
  }

  validation {
    condition     = try(var.data_residency.allowed_inference_geos, null) == null ? true : length(var.data_residency.allowed_inference_geos) > 0
    error_message = "data_residency.allowed_inference_geos must not be an empty list; use null for the API default."
  }

  validation {
    condition = (
      try(var.data_residency.allowed_inference_geos, null) == null ? true :
      contains(var.data_residency.allowed_inference_geos, "unrestricted") || contains(var.data_residency.allowed_inference_geos, "global") || var.data_residency.default_inference_geo != null
    )
    error_message = "data_residency.default_inference_geo is required when allowed_inference_geos excludes global, the API default."
  }
}

variable "external_key_id" {
  description = "CMEK configuration ID (`ekey_...`, or a KMS key ARN on Claude Platform on AWS). Write-once: it cannot be detached or replaced after attachment."
  type        = string
  default     = null

  validation {
    condition     = var.external_key_id == null ? true : trimspace(var.external_key_id) != ""
    error_message = "external_key_id must not be empty; use null when no key is attached."
  }
}

variable "user_profile_id" {
  description = "User profile bound to the workspace. Every inference request must then name it. Write-once."
  type        = string
  default     = null

  validation {
    condition     = var.user_profile_id == null ? true : trimspace(var.user_profile_id) != ""
    error_message = "user_profile_id must not be empty; use null when no user profile is bound."
  }
}

variable "deletion_protection" {
  description = "Overrides the profile default. Destroying a workspace archives it and its Developer API keys permanently."
  type        = bool
  default     = null
}

variable "members" {
  nullable    = false
  description = "Workspace roles keyed by user ID (`user_...`). Organization admins and billing members cannot be added; they hold a role in every workspace."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for r in values(var.members) : contains(["workspace_admin", "workspace_developer", "workspace_restricted_developer", "workspace_user"], r)])
    error_message = "members roles must be one of: workspace_admin, workspace_developer, workspace_restricted_developer, workspace_user."
  }

  validation {
    condition     = alltrue([for k in keys(var.members) : startswith(k, "user_")])
    error_message = "members keys must be user IDs (user_...). Emails are not accepted, to keep personal data out of configuration."
  }
}

variable "service_accounts" {
  nullable    = false
  description = "Service accounts for this workspace, keyed by name (organization-unique slug), with organization role `developer`. `federation` adds a rule bound only to this workspace."
  type = map(object({
    description = optional(string)
    role        = optional(string, "workspace_developer")
    federation = optional(object({
      issuer_id              = string
      rule_name              = optional(string)
      oauth_scope            = optional(string, "workspace:inference")
      audience               = optional(string)
      claims                 = optional(map(string))
      subject_prefix         = optional(string)
      condition              = optional(string)
      token_lifetime_seconds = optional(number, 900)
    }))
  }))
  default = {}

  validation {
    condition     = alltrue([for k in keys(var.service_accounts) : can(regex("^[a-z0-9][a-z0-9-]{0,254}$", k))])
    error_message = "service_accounts keys must be slugs of at most 255 characters: lowercase letters, digits and hyphens."
  }

  validation {
    condition = alltrue([
      for sa in values(var.service_accounts) : try(sa.federation.rule_name, null) == null ? true : can(regex("^[a-z0-9][a-z0-9-]{0,254}$", sa.federation.rule_name))
    ])
    error_message = "federation.rule_name must be a slug of at most 255 characters: lowercase letters, digits and hyphens."
  }

  validation {
    condition = alltrue([
      for sa in values(var.service_accounts) : sa.federation == null ? true : contains(["workspace:developer", "workspace:inference"], sa.federation.oauth_scope)
    ])
    error_message = "federation.oauth_scope must be workspace:developer or workspace:inference."
  }

  validation {
    condition = alltrue([
      for sa in values(var.service_accounts) : sa.federation == null ? true : (
        length(coalesce(sa.federation.claims, {})) > 0 ||
        try(trimspace(replace(sa.federation.subject_prefix, "/\\*+$/", "")) != "", false) ||
        try(!contains(["", "true"], trimspace(sa.federation.condition)), false)
      )
    ])
    error_message = "Each federation needs claims, a non-wildcard subject_prefix or a condition; an audience alone matches any token from the issuer."
  }

  validation {
    condition = alltrue([
      for sa in values(var.service_accounts) : !try(endswith(sa.federation.subject_prefix, "*"), false) ? true : (
        length(coalesce(sa.federation.claims, {})) > 0 || try(!contains(["", "true"], trimspace(sa.federation.condition)), false)
      )
    ])
    error_message = "A subject_prefix ending in * needs claims or a condition; a repository-wide prefix also matches pull request runs."
  }

  validation {
    condition = alltrue([
      for sa in values(var.service_accounts) : sa.federation == null ? true : (
        sa.federation.token_lifetime_seconds >= 60 && sa.federation.token_lifetime_seconds <= 86400 && floor(sa.federation.token_lifetime_seconds) == sa.federation.token_lifetime_seconds
      )
    ])
    error_message = "federation.token_lifetime_seconds must be a whole number between 60 and 86400."
  }
}

variable "spend_limit" {
  description = "Workspace spend cap. `amount_minor_units` is in the minor unit of the billing currency: 50000 is 500.00 in USD. Changing `period` deletes the limit and creates a new one."
  type = object({
    amount_minor_units = number
    period             = optional(string, "monthly")
  })
  default = null

  validation {
    condition     = var.spend_limit == null ? true : var.spend_limit.amount_minor_units >= 0 && floor(var.spend_limit.amount_minor_units) == var.spend_limit.amount_minor_units
    error_message = "spend_limit.amount_minor_units must be a non-negative whole number."
  }

  validation {
    condition     = var.spend_limit == null ? true : contains(["daily", "weekly", "monthly"], var.spend_limit.period)
    error_message = "spend_limit.period must be one of: daily, weekly, monthly."
  }
}

variable "spend_limit_api_enabled" {
  nullable    = false
  description = "Whether Anthropic enabled the early-access spend limit API. The module cannot verify it. When false, `spend_cap` must be attested in `external_controls`."
  type        = bool
  default     = false
}

variable "requirements" {
  nullable    = false
  description = "Requirements added to the profile's set. See docs/capability-matrix.md for the catalog."
  type        = set(string)
  default     = []
}

variable "external_controls" {
  nullable    = false
  description = "Attestations for requirements enforced outside Terraform, keyed by requirement."
  type = map(object({
    owner     = string
    reference = string
  }))
  default = {}
}

variable "exceptions" {
  nullable    = false
  description = "Time-boxed risk acceptances, keyed by requirement. `expires_on` is YYYY-MM-DD."
  type = map(object({
    owner      = string
    reason     = string
    expires_on = string
  }))
  default = {}
}

variable "max_exception_days" {
  nullable    = false
  description = "Longest allowed exception horizon, in days from the plan time."
  type        = number
  default     = 180
}

variable "audit_rate_limits" {
  nullable    = false
  description = "Reads the workspace's rate-limit overrides into the `rate_limits` output. Rate limits are read-only in provider 0.1.x."
  type        = bool
  default     = false
}

variable "input_path" {
  nullable    = false
  description = "Prefix that locates this workspace's inputs in the caller's configuration, used in violation messages. The root module sets it."
  type        = string
  default     = ""
}

variable "exception_warning_days" {
  nullable    = false
  description = "Exceptions that expire within this many days of the plan time are listed in `expiring_exceptions`."
  type        = number
  default     = 30

  validation {
    condition     = var.exception_warning_days >= 0 && floor(var.exception_warning_days) == var.exception_warning_days
    error_message = "exception_warning_days must be a non-negative whole number."
  }
}
