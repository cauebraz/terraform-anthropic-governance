output "report" {
  description = "Per-requirement result: status (`enforced`, `attested_external`, `accepted_exception`, `violation`), mechanism, detail, owner, reference and expires_on."
  value       = local.report
}

output "violations" {
  description = "Human-readable violations. An empty list means every requirement is enforced, attested or excepted."
  value       = local.violations
}
