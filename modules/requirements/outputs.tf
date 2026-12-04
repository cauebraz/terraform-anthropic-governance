output "report" {
  description = "Per-requirement result: status (`enforced`, `attested_external`, `accepted_exception`, `violation`), mechanism, detail, owner, reference and expires_on."
  value       = local.report
}

output "violations" {
  description = "Human-readable violations. An empty list means every requirement is enforced, attested or excepted."
  value       = local.violations
}

output "expiring_exceptions" {
  description = "Active exceptions that expire within `exception_warning_days`, keyed by requirement, with owner and expires_on."
  value       = local.expiring_exceptions
}
