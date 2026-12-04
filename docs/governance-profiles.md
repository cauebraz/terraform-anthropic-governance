# Governance profiles

A profile sets the default requirements and limits for a workspace. It exists so that hundreds of workspaces do not each restate the same policy, and so that a review can ask one question: is this workspace on the right profile?

| Setting | sandbox | standard | strict |
| --- | --- | --- | --- |
| Required controls | `ownership_tags`, `member_least_privilege`, `spend_cap` | same as sandbox | sandbox set plus `inference_geo_restricted`, `workload_identity_federation`, `spend_alerts` |
| Deletion protection default | false | true | true |
| Maximum `workspace_admin` members | 2 | 3 | 2 |
| Service account workspace roles (never `workspace_admin`) | developer, restricted developer, user | same | same |
| Maximum federation token lifetime | 3600 s | 3600 s | 900 s |
| Wildcard `subject_prefix` | allowed with `claims` or `condition` | allowed with `claims` or `condition` | rejected |
| `prod` or `production` environment | rejected | allowed | allowed |
| Allowed `data_classification` | public, internal | public, internal, confidential | all, including restricted |

`workspace_restricted_developer` (Workspace Limited Developer) hides session content in the Console only. Through the API it has the same access as `workspace_developer`, so choosing it does not reduce what a credential can do.

`strict` restricts inference to `us`, the only geo other than `global`. US-only inference is billed at 1.1x the standard rate on Claude 4.6 and later models. `allowed_inference_geos = ["global"]` does not satisfy `inference_geo_restricted`, because `global` lets inference run in any geography.

Every profile requires a spend cap. Sandbox and staging workspaces are where unbounded spend is most likely, because traffic there is unreviewed and often automated.

The profile is declared by the caller, and so is `data_classification`. The module rejects the `sandbox` profile for `environment = prod` or `production` and rejects a classification above the profile's limit, but it cannot detect a workspace whose declared classification or environment is false. Review profile choices in code review, for example with CODEOWNERS on the workspace definitions.

Add requirements per workspace with `requirements = [...]`. Profiles cannot be weakened per workspace except through a recorded exception.

## Choosing a profile

- `sandbox`: experiments, prototypes, personal exploration. Synthetic or public data only. Short-lived.
- `standard`: internal tools and non-production environments of products.
- `strict`: production, regulated data, customer data, anything with `restricted` classification.

## Sizing caps

- Size from expected demand: an approved forecast for new or ramping workloads, otherwise a recent month that was not an incident.
- Exclude incident months from the history used for sizing.
- Put alerts below the cap (`spend_alerts`). Alerts are external to this module.
- Treat the organization cap as a backstop, not as the primary control. It always applies, even when workspace caps add up to more, and a workspace cap cannot raise it.
- Use `period = "monthly"` unless Anthropic confirmed another period for the organization. The provider accepts `daily` and `weekly`, but not every organization can use every period, and the Console sets monthly limits.
- `amount_minor_units` is in the minor unit of the organization's billing currency: 250000 is 2,500.00 in USD.

## Exceptions

An exception is a time-boxed risk acceptance:

```hcl
exceptions = {
  member_least_privilege = {
    owner      = "payments-platform"
    reason     = "Two extra admins during the on-call tooling migration"
    expires_on = "2027-02-28"
  }
}
```

- `expires_on` must be within `max_exception_days` (default 180) of the plan time.
- An expired exception fails the plan, even if the requirement is no longer required. Remove it or renew it with a new review.
- Exceptions are the only way to proceed with an `unsupported` requirement such as `eu_data_residency`.

## External controls

An attestation names who enforces a control that the provider cannot:

```hcl
external_controls = {
  spend_alerts = {
    owner     = "finops"
    reference = "https://finops.example.com/alerts/payments-api-prod"
  }
}
```

Attestations do not expire automatically. Review them with the access review.
