# Security policy

## Reporting a vulnerability

Report vulnerabilities through GitHub private vulnerability reporting on this repository (Security -> Report a vulnerability). Do not open a public issue.

Include the affected version or commit, the configuration needed to reproduce, and the impact. Expect an acknowledgement within 5 business days.

Vulnerabilities in the Anthropic provider or API belong to Anthropic: see the provider's [SECURITY.md](https://github.com/anthropics/terraform-provider-anthropic/blob/main/SECURITY.md).

## Scope

In scope: a configuration this module accepts that grants broader access than documented, a control reported as enforced that is not, secrets reaching state or plan output through this module, and a governance requirement bypassed without an exception or attestation.

Out of scope: findings that require write access to the consumer's state backend or pipeline, and behavior of resources this module does not manage.
