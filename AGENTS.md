# Agent guide

For AI agents that use this module in an organization's configuration or change the module itself.

## What the module is

A Terraform module that declares Anthropic workspaces, spend caps, identities and telemetry, and fails the plan when a required control is not enforced, attested or excepted. Entry points:

| Need | Read |
| --- | --- |
| Inputs and outputs | `README.md` (generated tables), `variables.tf`, `outputs.tf` |
| Valid requirement keys and who enforces each | `docs/capability-matrix.md`, or the `requirement_catalog` output |
| Profile limits | `docs/governance-profiles.md`, `modules/workspace/profiles.tf` |
| Procedures: rename, import, cap changes, recovery | `docs/operations.md` |
| Working configurations | `examples/basic`, `examples/enterprise`, `examples/agent-sandbox` |

## Using the module

Add a workspace:

1. Copy an entry of `workspaces` from `examples/enterprise/main.tf`.
2. Set `ownership` from values the requester gave. All six fields are required.
3. Choose the profile from `docs/governance-profiles.md`. Production uses `standard` or `strict`.
4. Review the plan. The gate reports at plan time; fix each line of `Governance requirements not met` with the input the message names.

Reading a gate failure: each line names the scope, the requirement, its mechanism and the input that resolves it.

| Mechanism in the message | What resolves it |
| --- | --- |
| `native`, `terraform` | Configure the input the message names. |
| `external` | An `external_controls` entry. A person supplies it; see below. |
| `unsupported` | An exception, or removing the requirement. A person decides; see below. |

## Decisions that belong to a person

Stop and ask. Do not fill these in to make a plan pass:

- `external_controls`: `owner` and `reference` state that a named team runs a control outside Terraform. Use only values a person supplied. The module rejects placeholders such as `<team>` and `TBD`.
- `exceptions`: a risk acceptance with an owner and an expiry. The requester approves the owner, the reason and the date.
- `profile`, `ownership.environment` and `ownership.data_classification`: the module cannot verify them. Do not lower one to pass a check.
- `spend_limit_api_enabled`: true only when the organization confirmed that Anthropic enabled the API.
- `allow_content_export`, `allow_unrestricted_network`, `deletion_protection = false`: each one removes a default protection.
- User IDs, issuer IDs, key IDs and amounts come from the requester or from live data. Never invent an identifier.

After a plan, read the `expiring_exceptions` output and the `exceptions_expiring` warning. Report each entry to its owner; renewing one is the owner's decision.

## Changes that destroy something

Read `docs/operations.md` before any of these:

- Removing a workspace or renaming a service account archives it permanently.
- Setting `spend_limit` or `organization_spend_limit` to null, or turning `spend_limit_api_enabled` off, deletes the live limit.
- Changing a spend limit `period` deletes the limit before creating the new one.
- Renaming a `workspaces` key without a `moved` block destroys and recreates the workspace.

## Changing the module

- `just --list` shows the recipes. `just check` must pass before and after a change. Tests use a mocked provider and need no credentials.
- Every provider argument and behavior comes from the provider schema or the Anthropic documentation. `docs/capability-matrix.md` lists what was verified.
- A control is reported as `enforced` only when the provider configures it. Otherwise it is `external` or `unsupported` in the catalog.
- A new behavior has one passing and one failing test run.
- `just docs` regenerates the README tables. Update `docs/` in the same change.
- Commit titles follow Conventional Commits; Release Please writes `CHANGELOG.md` and the tags.
