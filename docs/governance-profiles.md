# Governance profiles

A profile sets the default requirements and limits for a workspace.

| Setting | sandbox | standard | strict |
| --- | --- | --- | --- |
| Required controls | `ownership_tags`, `member_least_privilege`, `spend_cap` | same | plus `inference_geo_restricted`, `workload_identity_federation`, `spend_alerts` |
| Deletion protection default | false | true | true |
| Maximum `workspace_admin` members | 2 | 3 | 2 |
| Maximum federation token lifetime | 3600 s | 3600 s | 900 s |
| Wildcard `subject_prefix` | with `claims` or `condition` | with `claims` or `condition` | rejected |
| `prod` or `production` environment | rejected | allowed | allowed |
| Allowed `data_classification` | public, internal | public, internal, confidential | all |

Service accounts never receive `workspace_admin`. Add requirements per workspace with `requirements = [...]`; a profile can only be weakened through an exception.

- `sandbox`: experiments and prototypes with synthetic or public data.
- `standard`: internal tools and non-production environments.
- `strict`: production, customer data, regulated data.

Notes:

- `strict` means US-only inference, billed at 1.1x on Claude 4.6 and later models. `global` does not count as a restriction.
- `workspace_restricted_developer` limits the Console only; through the API it has the access of `workspace_developer`.
- The caller declares the profile, the environment and the classification. Review them in code review, for example with CODEOWNERS on the workspace definitions.

## Sizing caps

- Size from an approved forecast, or from a recent month that was not an incident.
- The organization cap is a backstop. It always applies, even when workspace caps add up to more.
- Use `period = "monthly"` unless Anthropic confirmed another period for the organization.
- `amount_minor_units` is in the minor unit of the billing currency: 250000 is 2,500.00 in USD.

## Exceptions

```hcl
exceptions = {
  member_least_privilege = {
    owner      = "payments-platform"
    reason     = "Two extra admins during the on-call tooling migration"
    expires_on = "2027-02-28"
  }
}
```

- `expires_on` must be within `max_exception_days` (default 180, at most 365) of the plan time.
- An expired exception fails the plan until it is removed or renewed.
- An exception is the only way past an `unsupported` requirement such as `eu_data_residency`.

## External controls

```hcl
external_controls = {
  spend_alerts = {
    owner     = "finops"
    reference = "https://finops.example.com/alerts/payments-api-prod"
  }
}
```

Attestations do not expire. Review them with the access review.
