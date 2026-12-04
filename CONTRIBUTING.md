# Contributing

## Before you start

Open an issue for any change to the public interface, a profile, the requirement catalog or a default. Those changes affect every consumer's plan.

## Rules

- Every provider argument and behavior comes from the provider schema or Anthropic documentation, cited in the pull request. Do not infer behavior.
- A control is never reported as enforced unless the provider configures it. If the provider cannot enforce it, add it to the catalog as `external` or `unsupported`.
- New inputs are optional with secure defaults. Tightening a default is a breaking change and goes in [UPGRADING.md](UPGRADING.md).
- No new providers or external programs.
- Every behavior has a `terraform test` run with `mock_provider`: one run where it passes and one where it fails.
- Update [docs/capability-matrix.md](docs/capability-matrix.md) and the affected docs in the same pull request.

## Checks

```bash
just fmt
just docs
just check
```

Pull request titles follow [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/).
