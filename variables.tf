variable "workspaces" {
  nullable    = false
  description = "Governed workspaces keyed by a stable identifier. The key is the Terraform address; `name` defaults to it and can change without moving state. See modules/workspace for each attribute. `federation.issuer` is a key of `federation_issuers` or an existing issuer ID (`fdis_...`)."
  type = map(object({
    name          = optional(string)
    profile       = optional(string)
    display_color = optional(string)
    ownership = object({
      team                = string
      owner               = string
      cost_center         = string
      application         = string
      environment         = string
      data_classification = string
    })
    extra_tags = optional(map(string), {})
    data_residency = optional(object({
      workspace_geo          = optional(string)
      allowed_inference_geos = optional(list(string))
      default_inference_geo  = optional(string)
    }))
    external_key_id     = optional(string)
    user_profile_id     = optional(string)
    deletion_protection = optional(bool)
    members             = optional(map(string), {})
    service_accounts = optional(map(object({
      description = optional(string)
      role        = optional(string, "workspace_developer")
      federation = optional(object({
        issuer                 = string
        rule_name              = optional(string)
        oauth_scope            = optional(string, "workspace:inference")
        audience               = optional(string)
        claims                 = optional(map(string))
        subject_prefix         = optional(string)
        condition              = optional(string)
        token_lifetime_seconds = optional(number, 900)
      }))
    })), {})
    spend_limit = optional(object({
      amount_minor_units = number
      period             = optional(string, "monthly")
    }))
    requirements = optional(set(string), [])
    external_controls = optional(map(object({
      owner     = string
      reference = string
    })), {})
    exceptions = optional(map(object({
      owner      = string
      reason     = string
      expires_on = string
    })), {})
    audit_rate_limits = optional(bool, false)
  }))
  default = {}

  validation {
    condition     = alltrue([for k in keys(var.workspaces) : can(regex("^[a-z0-9][a-z0-9-]*$", k))])
    error_message = "workspaces keys must be slugs: lowercase letters, digits and hyphens."
  }

  validation {
    condition     = length(flatten([for w in values(var.workspaces) : keys(w.service_accounts)])) == length(distinct(flatten([for w in values(var.workspaces) : keys(w.service_accounts)])))
    error_message = "Service account names must be unique across all workspaces; the API enforces organization-wide uniqueness."
  }

  validation {
    condition = length(flatten([
      for w in values(var.workspaces) : [for k, sa in w.service_accounts : coalesce(sa.federation.rule_name, k) if sa.federation != null]
      ])) == length(distinct(flatten([
        for w in values(var.workspaces) : [for k, sa in w.service_accounts : coalesce(sa.federation.rule_name, k) if sa.federation != null]
    ])))
    error_message = "Federation rule names (rule_name, or the service account name when unset) must be unique across all workspaces; the API enforces organization-wide uniqueness."
  }
}

variable "default_profile" {
  nullable    = false
  description = "Profile for workspaces that do not set one."
  type        = string
  default     = "standard"

  validation {
    condition     = contains(["sandbox", "standard", "strict"], var.default_profile)
    error_message = "default_profile must be one of: sandbox, standard, strict."
  }
}

variable "spend_limit_api_enabled" {
  nullable    = false
  description = "Whether Anthropic enabled the early-access organization and workspace spend limit API for the organization. Self-declared: the module cannot verify it. When false, spend caps must be set outside Terraform and attested."
  type        = bool
  default     = false
}

variable "organization_spend_limit" {
  description = "Organization-wide backstop cap, in minor units of the billing currency. It always applies, even when workspace caps add up to more. Not every organization can use every `period`; the Console sets monthly limits."
  type = object({
    amount_minor_units = number
    period             = optional(string, "monthly")
  })
  default = null

  validation {
    condition     = var.organization_spend_limit == null ? true : var.organization_spend_limit.amount_minor_units >= 0 && floor(var.organization_spend_limit.amount_minor_units) == var.organization_spend_limit.amount_minor_units
    error_message = "organization_spend_limit.amount_minor_units must be a non-negative whole number."
  }

  validation {
    condition     = var.organization_spend_limit == null ? true : contains(["daily", "weekly", "monthly"], var.organization_spend_limit.period)
    error_message = "organization_spend_limit.period must be one of: daily, weekly, monthly."
  }
}

variable "federation_issuers" {
  nullable    = false
  description = "External OIDC issuers trusted for workload identity federation, keyed by issuer name (organization-unique slug). JTI replay protection is always on. Do not declare the issuer behind the Console-created org:admin bootstrap rule here; the API refuses updates to it."
  type = map(object({
    issuer_url               = string
    max_jwt_lifetime_seconds = optional(number, 3600)
    deletion_protection      = optional(bool, true)
    jwks = optional(object({
      discovery_base = optional(string)
      explicit_url   = optional(string)
      ca_cert_pem    = optional(string)
    }))
  }))
  default = {}

  validation {
    condition     = alltrue([for k in keys(var.federation_issuers) : can(regex("^[a-z0-9][a-z0-9-]{0,254}$", k))])
    error_message = "federation_issuers keys must be slugs of at most 255 characters: lowercase letters, digits and hyphens."
  }

  validation {
    condition     = alltrue([for i in values(var.federation_issuers) : startswith(i.issuer_url, "https://")])
    error_message = "issuer_url must use https."
  }

  validation {
    condition     = alltrue([for i in values(var.federation_issuers) : i.max_jwt_lifetime_seconds >= 1 && i.max_jwt_lifetime_seconds <= 176400 && floor(i.max_jwt_lifetime_seconds) == i.max_jwt_lifetime_seconds])
    error_message = "max_jwt_lifetime_seconds must be a whole number between 1 and 176400."
  }

  validation {
    condition     = alltrue([for i in values(var.federation_issuers) : i.jwks == null ? true : !(i.jwks.discovery_base != null && i.jwks.explicit_url != null)])
    error_message = "jwks accepts discovery_base or explicit_url, not both."
  }
}

variable "compliance_api" {
  description = "Desired Compliance API state: `enabled`, `disabled`, or null to leave it unmanaged. Removing the resource does not change the API; set `disabled` first to turn it off."
  type        = string
  default     = null

  validation {
    condition     = var.compliance_api == null ? true : contains(["enabled", "disabled"], var.compliance_api)
    error_message = "compliance_api must be enabled, disabled or null."
  }
}

variable "telemetry_destinations" {
  nullable    = false
  description = "OpenTelemetry (OTLP/HTTP) destinations, keyed by a stable identifier. `workspaces` selects coverage by workspace key: `all = true`, `include`, or `all = true` with `exclude`. `all` covers every workspace in the organization, including ones this module does not manage and ones created later. `content_mode = \"content\"` exports prompts and completions; it requires `allow_content_export = true` and an `include` list."
  type = map(object({
    endpoint_url = string
    display_name = optional(string)
    workspaces = object({
      all     = optional(bool, false)
      include = optional(set(string), [])
      exclude = optional(set(string), [])
    })
    enabled              = optional(bool, true)
    content_mode         = optional(string, "metadata_only")
    allow_content_export = optional(bool, false)
    max_content_bytes    = optional(number)
    traces_endpoint_url  = optional(string)
    headers_wo_version   = optional(number)
  }))
  default = {}

  validation {
    condition = alltrue([
      for d in values(var.telemetry_destinations) :
      can(regex("^https://[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?(:443)?(/[^?#@]*)?$", d.endpoint_url)) && !can(regex("^https://[0-9.]+(:|/|$)", d.endpoint_url)) && length(d.endpoint_url) <= 2048
    ])
    error_message = "telemetry endpoint_url must be an https URL with a hostname (not an IP address), port 443 if any, and no query string, fragment or credentials, at most 2048 characters."
  }

  validation {
    condition     = alltrue([for d in values(var.telemetry_destinations) : length(d.workspaces.include) <= 100 && length(d.workspaces.exclude) <= 100])
    error_message = "A telemetry destination lists at most 100 workspaces in include or exclude."
  }

  validation {
    condition     = alltrue([for d in values(var.telemetry_destinations) : d.max_content_bytes == null ? true : d.max_content_bytes >= 1 && floor(d.max_content_bytes) == d.max_content_bytes])
    error_message = "max_content_bytes must be a whole number of at least 1."
  }

  validation {
    condition     = alltrue([for d in values(var.telemetry_destinations) : d.content_mode != "content" || !d.workspaces.all])
    error_message = "content_mode = content requires an explicit workspaces.include list. all = true also covers workspaces this module does not manage and workspaces created later, whose data classification it cannot check."
  }

  validation {
    condition     = alltrue([for d in values(var.telemetry_destinations) : contains(["metadata_only", "content"], d.content_mode)])
    error_message = "content_mode must be metadata_only or content."
  }

  validation {
    condition     = alltrue([for d in values(var.telemetry_destinations) : d.content_mode != "content" || d.allow_content_export])
    error_message = "content_mode = content exports prompt and completion content; set allow_content_export = true to confirm."
  }

  validation {
    condition     = alltrue([for d in values(var.telemetry_destinations) : d.workspaces.all ? length(d.workspaces.include) == 0 : length(d.workspaces.exclude) == 0 && length(d.workspaces.include) > 0])
    error_message = "workspaces must be either all = true (optionally with exclude) or a non-empty include list."
  }
}

variable "telemetry_headers" {
  nullable    = false
  description = "Request headers per telemetry destination key, such as the collector's authorization header. Write-only: never stored in state or plans. Change the destination's headers_wo_version to send new values."
  type        = map(map(string))
  default     = {}
  sensitive   = true
  ephemeral   = true

  validation {
    condition     = alltrue([for k in keys(var.telemetry_headers) : try(var.telemetry_destinations[k].headers_wo_version != null, false)])
    error_message = "Each telemetry_headers key must name a telemetry destination that sets headers_wo_version; otherwise the headers would not be sent."
  }
}

variable "organization_requirements" {
  nullable    = false
  description = "Organization-level requirements added to the baseline (`org_spend_cap`). See docs/capability-matrix.md for the catalog."
  type        = set(string)
  default     = []
}

variable "organization_external_controls" {
  nullable    = false
  description = "Attestations for organization requirements enforced outside Terraform, keyed by requirement."
  type = map(object({
    owner     = string
    reference = string
  }))
  default = {}
}

variable "organization_exceptions" {
  nullable    = false
  description = "Time-boxed risk acceptances for organization requirements, keyed by requirement. `expires_on` is YYYY-MM-DD."
  type = map(object({
    owner      = string
    reason     = string
    expires_on = string
  }))
  default = {}
}

variable "max_exception_days" {
  nullable    = false
  description = "Longest allowed exception horizon, in days from the plan time, for every scope. At most 365."
  type        = number
  default     = 180
}
