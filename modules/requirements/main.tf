locals {
  now = plantimestamp()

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
        v.mechanism == "native" ? "Configure it, or record an exception with owner, reason and expires_on." :
        v.mechanism == "external" ? "Record an external_controls entry with the owner and evidence reference of the control that enforces it." :
        v.mechanism == "unsupported" ? "The provider cannot enforce it. Record an exception with owner, reason and expires_on, or remove the requirement." :
        "Fix the configuration."
      ) if v.status == "violation"
    ],
  )
}
