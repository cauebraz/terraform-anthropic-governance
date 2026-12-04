locals {
  now = plantimestamp()

  placeholders = ["todo", "tbd", "n/a", "na", "none", "unknown", "placeholder", "changeme", "example", "test", "owner", "team", "reference", "evidence", "reason", "why", "x", "-"]

  unknown_requirements = sort([for r in var.required : r if !contains(keys(var.catalog), r)])

  active_exceptions = {
    for k, e in var.exceptions : k => e
    if timecmp(local.now, "${e.expires_on}T23:59:59Z") < 0
  }

  expired_exceptions = sort([for k, e in var.exceptions : k if !contains(keys(local.active_exceptions), k)])

  excessive_exceptions = sort([
    for k, e in var.exceptions : k
    if timecmp("${e.expires_on}T00:00:00Z", timeadd(local.now, "${var.max_exception_days * 24}h")) > 0
  ])

  expiring_exceptions = {
    for k, e in local.active_exceptions : k => {
      owner      = e.owner
      expires_on = e.expires_on
    } if timecmp("${e.expires_on}T23:59:59Z", timeadd(local.now, "${var.exception_warning_days * 24}h")) <= 0
  }

  evaluated = {
    for r in var.required : r => {
      mechanism = var.catalog[r].mechanism
      detail    = var.catalog[r].detail
      status = (
        contains(["native", "terraform"], var.catalog[r].mechanism) && var.catalog[r].satisfied ? "enforced" :
        var.catalog[r].mechanism == "external" && contains(keys(var.external_controls), r) ? "attested_external" :
        contains(keys(local.active_exceptions), r) ? "accepted_exception" :
        "violation"
      )
    } if contains(keys(var.catalog), r)
  }

  report = {
    for r, v in local.evaluated : r => merge(v, {
      owner      = v.status == "attested_external" ? var.external_controls[r].owner : v.status == "accepted_exception" ? local.active_exceptions[r].owner : null
      reference  = v.status == "attested_external" ? var.external_controls[r].reference : null
      expires_on = v.status == "accepted_exception" ? local.active_exceptions[r].expires_on : null
    })
  }

  exception_hint = {
    for r in var.required : r => "${var.exception_input}.${r} = { owner = \"<team>\", reason = \"<why>\", expires_on = \"YYYY-MM-DD\" }"
  }

  violations = concat(
    [for r in local.unknown_requirements : "${var.scope}: requirement '${r}' is not in the control catalog"],
    [for k in local.expired_exceptions : "${var.scope}: exception '${k}' expired on ${var.exceptions[k].expires_on}"],
    [for k in local.excessive_exceptions : "${var.scope}: exception '${k}' expires more than ${var.max_exception_days} days ahead"],
    [
      for r, v in local.evaluated : format(
        "%s: requirement '%s' is not met (%s). %s",
        var.scope,
        r,
        v.mechanism,
        v.mechanism == "external" ? "Add ${var.attestation_input}.${r} = { owner = \"<team>\", reference = \"<evidence>\" } with values from the team that runs the control." :
        v.mechanism == "unsupported" ? "No mechanism exists. Remove the requirement, or add ${local.exception_hint[r]} approved by the risk owner." :
        "Fix: ${coalesce(var.catalog[r].fix, var.catalog[r].detail)}. Or add ${local.exception_hint[r]} approved by the risk owner."
      ) if v.status == "violation"
    ],
  )
}
