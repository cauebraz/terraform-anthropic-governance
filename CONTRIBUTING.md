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
- A violation message names the input that resolves it. AI agents read these messages and [AGENTS.md](AGENTS.md) to use the module; keep both accurate.

## Checks

```bash
just fmt
just docs
just check
```

Pull request titles follow [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/).

## Releases

Releases are automated with [Release Please](https://github.com/googleapis/release-please) (`.github/workflows/release.yml`, `release-please-config.json`, `.release-please-manifest.json`).

- Every push to `main` updates a release pull request that bumps the version and writes `CHANGELOG.md` from the commit titles. With squash merge, the pull request title is the commit title.
- Merging the release pull request creates the tag `vX.Y.Z` and the GitHub release.
- `feat` and `fix` commits produce a release. `fix` bumps the patch version and `feat` the minor version. Before 1.0.0, a breaking change (`!` and a `BREAKING CHANGE:` footer) also bumps the minor version instead of the major one.
- Do not edit `CHANGELOG.md` or the manifest by hand. A breaking change also adds its migration to `UPGRADING.md` in the same pull request.
