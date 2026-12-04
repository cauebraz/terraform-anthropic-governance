# Control mapping

This table maps technical controls in this module to frameworks that an audit or assessment may reference. It shows where configuration from this module can serve as supporting evidence.

Using this module does not make an organization compliant with, or certified against, any framework. Each framework also requires policies, processes, people and evidence that no Terraform module provides. Mappings reflect the authors' reading of each framework. Confirm them with your auditor or DPO. Identifiers were checked against the published criteria and control titles; ISO/IEC 27001 control text is paywalled, so those cells rest on titles only.

References: SOC 2 Trust Services Criteria (2017, revised points of focus 2022); ISO/IEC 27001:2022 Annex A; NIST AI RMF 1.0 (AI 100-1); CIS Critical Security Controls v8.1; GDPR (Regulation (EU) 2016/679); LGPD (Lei 13.709/2018).

| Control in this module | Mechanism | SOC 2 | ISO 27001:2022 | NIST AI RMF | CIS v8.1 | GDPR | LGPD |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Workspace isolation per team, application and environment | native | CC6.1 | A.5.15, A.8.3, A.8.31 | GOVERN 1.4 | 3.3, 3.12 | Art. 25, 32 | Art. 46 |
| Ownership tags and `cost_allocation` output | terraform | CC6.1 | A.5.9 | GOVERN 1.6 | - | Art. 5(2) | Art. 6, X |
| Spend caps (workspace and organization) | native or external | - | A.8.6 | - | - | - | - |
| Workspace roles within profile limits | terraform | CC6.1, CC6.3 | A.5.15, A.5.18, A.8.2 | - | 3.3, 6.8 | Art. 32 | Art. 46 |
| Service accounts with federation, no stored keys | native | CC6.1, CC6.6 | A.5.16, A.5.17, A.8.5 | - | 5.6, 6.7 | Art. 32 | Art. 46 |
| Federation rule bound to one workspace, short tokens, JTI replay protection | native | CC6.1, CC6.6 | A.8.5 | - | 6.7 | Art. 32 | Art. 46 |
| Deletion protection | native | CC8.1 | A.8.32 | - | - | Art. 32(1)(b) | Art. 46 |
| Governance gate (fail closed, exceptions with owner and expiry) | terraform | CC5.2, CC5.3, CC8.1 | A.5.36, A.8.9, A.8.32 | GOVERN 1.4, MANAGE 1.3 | 4.1, 4.6 | Art. 24, 25 | Art. 50 |
| Inference geography restriction (`us` only) | native | CC6.7 | A.5.31, A.5.34 | - | - | Art. 44 | Art. 33 |
| Customer-managed encryption keys | native | CC6.1 | A.8.24 | - | 3.11 | Art. 32(1)(a) | Art. 46 |
| Compliance API enabled | native | CC7.2 | A.8.15 | MANAGE 4.1 | 8.2, 8.12 | Art. 5(2) | Art. 6, X |
| OpenTelemetry export, metadata only by default | native | CC7.2 | A.8.15, A.8.16 | MEASURE 2.4, MANAGE 4.1 | 8.2, 8.9 | Art. 5(1)(c), 25(2) | Art. 6, III |
| Content export blocked for restricted workspaces | terraform | CC6.7 | A.5.12, A.5.14, A.8.12 | - | 3.12 | Art. 5(1)(f), 25 | Art. 46 |
| Agent egress limited by default | native | CC6.6 | A.8.20, A.8.23 | - | 13.4 | Art. 32 | Art. 46 |
| Scheduled drift detection (consumer pipeline) | external | CC7.1 | A.8.9 | - | 4.1, 4.6 | Art. 32(1)(d) | Art. 46 |

A `-` means no identifier in that framework addresses the control closely enough to cite. Spend caps are a financial control; ISO A.8.6 (capacity management) is the nearest match and is thematic.

The inference geography row supports GDPR Art. 44 and LGPD Art. 33 only where the permitted geography matches the residency requirement. The only restriction available is `us`; for personal data from the EU or Brazil, processing in the US is itself an international transfer that needs its own legal basis.

## Gaps the module reports instead of hiding

| Need | Why it is a gap | Framework pressure |
| --- | --- | --- |
| EU or other non-US data residency | `workspace_geo` accepts only `us` in provider 0.1.0 and inference geos are `us` and `global`. Requirement `eu_data_residency` is `unsupported`. | GDPR Chapter V transfers; LGPD Art. 33. |
| Data retention configuration | Zero data retention is enabled by Anthropic per organization; not exposed by the API. Requirement `zero_data_retention` is `external`. | GDPR Art. 5(1)(e); LGPD Art. 15, 16. |
| API key rotation and revocation | Not a provider resource. Requirement `api_key_lifecycle` is `external`. | SOC 2 CC6.1, CC6.2; ISO A.5.17; CIS 6.2. |
| Spend alerts below the cap | No alert resource. Requirement `spend_alerts` is `external`. | Internal financial controls. |
| Organization admins and SSO | Console and IdP. Requirements `admin_access_review` and `sso_enforcement` are `external`. | SOC 2 CC6.2, CC6.3; ISO A.5.18, A.8.2, A.8.5; CIS 5.4, 6.5, 6.7. |
