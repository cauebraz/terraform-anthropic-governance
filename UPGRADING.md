# Upgrading

## Provider upgrades

The provider is a public beta and may ship breaking changes in a minor version. This module constrains it to `>= 0.1.0, < 0.2.0`. Support for a new provider minor version ships as a new release of this module.

On every provider upgrade, before raising the constraint:

1. Read the provider [CHANGELOG](https://github.com/anthropics/terraform-provider-anthropic/blob/main/CHANGELOG.md) and the registry pages of every resource in [docs/capability-matrix.md](docs/capability-matrix.md).
2. Re-verify each row of the capability matrix and each requirement's mechanism. A capability that becomes available moves a requirement from `external` or `unsupported` to `native`; that changes consumers' plans and needs a changelog entry.
3. Run `just check`.
4. In a test organization, plan an unchanged configuration with the new provider and confirm it shows no changes.

In consuming configurations, upgrade the provider in its own change: run init with `-upgrade`, commit `.terraform.lock.hcl`, and review a plan that should show no changes.

## Module upgrades

Releases are tagged `vX.Y.Z` by Release Please. Pin the module to the commit SHA of a release tag, with the version in a comment. Read the changelog entries between the two versions. Breaking changes list their migration below.

Changes that count as breaking for this module:

- A requirement added to a profile: existing workspaces on that profile fail the plan until they configure, attest or except it.
- A default that becomes stricter, for example a shorter token lifetime.
- A change to a resource address. Each one ships with `moved` blocks.

## Versions

### Unreleased

First release. No migration.
