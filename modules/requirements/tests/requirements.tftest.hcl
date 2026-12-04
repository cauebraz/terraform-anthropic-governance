variables {
  scope = "unit"
  catalog = {
    native_on   = { mechanism = "native", satisfied = true, detail = "configured" }
    native_off  = { mechanism = "native", satisfied = false, detail = "not configured" }
    outside     = { mechanism = "external", satisfied = false, detail = "external" }
    impossible  = { mechanism = "unsupported", satisfied = false, detail = "no mechanism" }
    plan_checks = { mechanism = "terraform", satisfied = true, detail = "validated" }
  }
  required = ["native_on", "plan_checks"]
}

run "satisfied_requirements_have_no_violations" {
  command = plan

  assert {
    condition     = length(output.violations) == 0
    error_message = "satisfied requirements must not produce violations"
  }

  assert {
    condition     = output.report["native_on"].status == "enforced" && output.report["plan_checks"].status == "enforced"
    error_message = "satisfied native and terraform requirements must be enforced"
  }
}

run "unconfigured_native_is_a_violation" {
  command = plan

  variables {
    required = ["native_off"]
  }

  assert {
    condition     = length(output.violations) == 1 && output.report["native_off"].status == "violation"
    error_message = "an unconfigured native control must be a violation"
  }
}

run "attestation_cannot_cover_unconfigured_native" {
  command = plan

  variables {
    required = ["native_off"]
    external_controls = {
      native_off = { owner = "platform", reference = "RUN-1" }
    }
  }

  assert {
    condition     = length(output.violations) >= 1 && output.report["native_off"].status == "violation"
    error_message = "an attestation must not satisfy a native control that is not configured"
  }
}

run "external_needs_attestation" {
  command = plan

  variables {
    required = ["outside"]
  }

  assert {
    condition     = length(output.violations) == 1
    error_message = "an external control without attestation must be a violation"
  }
}

run "external_with_attestation" {
  command = plan

  variables {
    required          = ["outside"]
    external_controls = { outside = { owner = "secops", reference = "SEC-1" } }
  }

  assert {
    condition     = length(output.violations) == 0 && output.report["outside"].status == "attested_external" && output.report["outside"].reference == "SEC-1"
    error_message = "an attested external control must pass and carry its reference"
  }
}

run "external_violation_names_the_input" {
  command = plan

  variables {
    required          = ["outside"]
    attestation_input = "workspaces[\"a\"].external_controls"
  }

  assert {
    condition     = strcontains(output.violations[0], "workspaces[\"a\"].external_controls.outside = { owner")
    error_message = "an external violation must name the exact input that resolves it"
  }
}

run "native_violation_carries_the_fix" {
  command = plan

  variables {
    catalog = {
      native_off = { mechanism = "native", satisfied = false, detail = "not configured", fix = "set example_input = true" }
    }
    required = ["native_off"]
  }

  assert {
    condition     = strcontains(output.violations[0], "Fix: set example_input = true") && strcontains(output.violations[0], "exceptions.native_off = { owner")
    error_message = "a native violation must carry the catalog fix and the exception input"
  }
}

run "attestation_cannot_cover_unsupported" {
  command = plan

  variables {
    required          = ["impossible"]
    external_controls = { impossible = { owner = "secops", reference = "SEC-2" } }
  }

  assert {
    condition     = length(output.violations) == 1
    error_message = "an attestation must not satisfy an unsupported requirement"
  }
}

run "unsupported_with_active_exception" {
  command = plan

  variables {
    required   = ["impossible"]
    exceptions = { impossible = { owner = "ciso", reason = "accepted for pilot", expires_on = formatdate("YYYY-MM-DD", timeadd(timestamp(), "240h")) } }
  }

  assert {
    condition     = length(output.violations) == 0 && output.report["impossible"].status == "accepted_exception" && output.report["impossible"].owner == "ciso"
    error_message = "an active exception must accept an unsupported requirement"
  }
}

run "expired_exception_is_a_violation_even_when_unused" {
  command = plan

  variables {
    exceptions = { impossible = { owner = "ciso", reason = "old", expires_on = "2020-01-01" } }
  }

  assert {
    condition     = length(output.violations) == 1
    error_message = "an expired exception must be reported"
  }
}

run "malformed_exception_date_rejected" {
  command = plan

  variables {
    exceptions = { impossible = { owner = "ciso", reason = "x", expires_on = "31/12/2026" } }
  }

  expect_failures = [var.exceptions]
}

run "exception_inside_warning_window_is_listed" {
  command = plan

  variables {
    required   = ["impossible"]
    exceptions = { impossible = { owner = "ciso", reason = "pilot", expires_on = formatdate("YYYY-MM-DD", timeadd(timestamp(), "240h")) } }
  }

  assert {
    condition     = length(output.violations) == 0 && output.expiring_exceptions["impossible"].owner == "ciso"
    error_message = "an active exception that expires within the warning window must be listed"
  }
}

run "exception_outside_warning_window_is_not_listed" {
  command = plan

  variables {
    required   = ["impossible"]
    exceptions = { impossible = { owner = "ciso", reason = "pilot", expires_on = formatdate("YYYY-MM-DD", timeadd(timestamp(), "2400h")) } }
  }

  assert {
    condition     = length(output.violations) == 0 && length(output.expiring_exceptions) == 0
    error_message = "an exception that expires after the warning window must not be listed"
  }
}

run "placeholder_attestation_is_rejected" {
  command = plan

  variables {
    required          = ["outside"]
    external_controls = { outside = { owner = "<team>", reference = "SEC-1" } }
  }

  expect_failures = [var.external_controls]
}

run "placeholder_word_attestation_is_rejected" {
  command = plan

  variables {
    required          = ["outside"]
    external_controls = { outside = { owner = "secops", reference = "TBD" } }
  }

  expect_failures = [var.external_controls]
}

run "placeholder_exception_is_rejected" {
  command = plan

  variables {
    required   = ["impossible"]
    exceptions = { impossible = { owner = "todo", reason = "accepted for pilot", expires_on = formatdate("YYYY-MM-DD", timeadd(timestamp(), "2400h")) } }
  }

  expect_failures = [var.exceptions]
}
