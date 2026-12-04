# enterprise

Two applications x three environments generated from maps, plus a research sandbox:

- `dev` -> `sandbox` profile, `staging` -> `standard`, `prod` -> `strict` with US-only inference.
- Caps derived from each application's production cap.
- One GitHub Actions deploy identity per workspace, matched on repository ID, owner ID, GitHub environment and push events, with `workspace:developer` scope.
- Organization backstop cap, Compliance API, OpenTelemetry export in `metadata_only` mode with a write-only authorization header.
- Organization requirements include `audit_log_api`, `telemetry_export` and an attested `admin_access_review`.

`otel_authorization_header` is ephemeral: supply it from the pipeline secret store, for example `TF_VAR_otel_authorization_header`.

This example assumes the organization has the early-access spend limit API (`spend_limit_api_enabled = true`).
