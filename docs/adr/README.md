# Architecture decision records

Each record captures one significant decision: the situation that forced
it, what was decided, what it costs, and what else was considered. Records
are never rewritten after the fact. A later decision supersedes an earlier
one in a new record, so the reasoning stays visible as the platform
evolves.

| # | Decision | Area | Date |
|---|---|---|---|
| [0001](0001-pipeline-first-only-the-pipeline-changes-azure.md) | Pipeline first, and only the pipeline changes Azure | Delivery | 2026-09 |
| [0002](0002-azure-devops-without-app-registrations.md) | Azure DevOps without app registrations | Delivery, identity | 2026-09; 2026-10-09 |
| [0003](0003-state-follows-its-failure-domain.md) | Terraform state follows its failure domain | Resilience | 2026-09-30 |
| [0004](0004-disaster-recovery-by-geo-restore.md) | Disaster recovery by geo-restore behind a DNS alias | Resilience | 2026-09-26 |
| [0005](0005-key-less-identity-only-data-access.md) | Key-less, identity-only data access | Security | 2026-09; 2026-10-13 |
| [0006](0006-tier-zero-separates-deploying-from-granting.md) | Tier 0 separates deploying from granting access | Security, identity | 2026-10-09 to 2026-10-11 |
| [0007](0007-golden-agent-image.md) | A golden agent image, built and scanned by pull request | Supply chain | 2026-10-12 |
| [0008](0008-firewalls-with-service-endpoints.md) | Firewalls with service endpoints, not private endpoints | Network security | 2026-10-12 |
| [0009](0009-report-everything-deny-what-passes.md) | Report everything, deny what already passes | Governance | 2026-09-29; 2026-10-09 |
| [0010](0010-one-control-catalog-keyed-to-nist.md) | One control catalog, keyed to NIST SP 800-53 | Compliance | 2026-09-28 |
| [0011](0011-risk-register-as-code.md) | A risk register as code, with an enforced appetite | Risk | 2026-10-15 |
| [0012](0012-fictional-company-real-evidence.md) | A fictional company, real evidence | Program | 2026-10-15 |
| [0013](0013-state-replicas-copied-by-the-pipeline.md) | State replicas copied by the pipeline, not object replication | Resilience, cost | 2026-10-17 |
| [0014](0014-matters-as-containers-holds-as-code.md) | Matters as containers, holds as code | Stage 07, data protection | 2026-10-17 |
| [0015](0015-a-public-showcase-with-private-writes.md) | A public showcase with private writes | Program, publication | 2026-10-25 |
| [0016](0016-wind-down-keep-the-showcase.md) | Wind the platform down, keep the showcase | Program, cost | 2026-10-29 |

**Constraints behind many of these decisions:** an Azure for Students
subscription in a university tenant that forbids app registrations; five
allowed regions; a $100 budget (one Azure for Students credit for 12 months, at first read as $100 a month; ADR-0016); and one person in every role.
