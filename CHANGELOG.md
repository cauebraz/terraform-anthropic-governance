# Changelog

All notable changes are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html). Before 1.0.0, a minor version may contain breaking changes; each one is listed with its migration in [UPGRADING.md](UPGRADING.md).

## [Unreleased]

### Added

- Root organization module: governed workspaces with `for_each`, federation issuers with JTI replay protection, organization spend cap, Compliance API state, OpenTelemetry destinations with write-only headers, `governance_report` and `cost_allocation` outputs.
- `modules/workspace`: ownership tags, `sandbox`, `standard` and `strict` profiles, members by user ID, service accounts with single-workspace federation, workspace spend cap, data residency, CMEK and user profile passthrough, rate-limit audit.
- `modules/requirements`: provider-free control evaluation with attestations and expiring exceptions.
- `modules/agent-environment`: Managed Agents environment with limited egress by default and an optional vault.
- Tests with `mock_provider`, CI, capability matrix, control mapping and operations guide.

Tested with Terraform 1.17.3 and provider `anthropics/anthropic` 0.1.0 (schemas and mocked plans only; no live apply).
