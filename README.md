![DW Security Services, LLC](brand/logo-wordmark.svg)

# An audit-ready Azure platform, built entirely as code

The cloud platform of **DW Security Services, LLC**, an eDiscovery provider.
Every resource is Terraform, every change goes through one pipeline, nobody
changes Azure by hand, and the compliance evidence for thirteen frameworks
is generated from the same repository on every merge.

> **Read this first.** DW Security Services is a **fictional** company. The
> platform, its controls and its evidence are **real**. One person - the
> system owner - designed, built and operates it and holds every role.
> Exactly where the line falls:
> [what is real and what is simulated](compliance/documents/statement-real-and-simulated.md).

## At a glance

| Area | Where it stands (2026-10-15) |
|---|---|
| **Change control** | About 125 pull requests. Each is planned by an automated dry run, reviewed, approved and deployed by the pipeline; a nightly run detected any change made outside it (2026-10-06 to 2026-10-29) |
| **Regions** | West US (primary), Canada Central (disaster recovery), North Central US (Terraform state). Any single region can be lost without blocking changes or recovery |
| **Security** | No storage keys or database passwords: identity-only data access. Deny-by-default firewalls on every data service. Fourteen Azure Policy deny rules. The pipeline proves its own permission limits on every run |
| **Resilience** | A full disaster recovery drill passed in every direction; restore measured at about 48 minutes against a 2-hour target |
| **Compliance** | ISO/IEC 27001 (with 27017, 27018, 27701), SOC 2, PCI DSS, HIPAA, FERPA, NIST CSF 2.0, NIST SP 800-53 and 800-171, CIS Azure and the Microsoft cloud security benchmark - from **one control catalog** |
| **Risk** | 29 risks kept as code; the pipeline enforces a low risk appetite |
| **Cost** | One $100 Azure for Students credit for 12 months: $61.53 by 2026-10-28, then wound down to about $1 a month with the showcase kept ([ADR-0016](docs/adr/0016-wind-down-keep-the-showcase.md)) |

## A five-minute tour

1. **How a change happens.** The [pipeline](azure-pipelines.yml) plans
   every affected Terraform root on each pull request and runs Checkov,
   the compliance completeness check and a disaster-recovery parity check.
   Merging deploys dev, then test, then production, each production and
   tier-0 step behind a recorded approval
   ([change management](compliance/documents/procedure-change-management.md)).
2. **The security architecture.**
   [System description](compliance/documents/system-description.md) and
   the [client data flow with its trust boundaries](compliance/documents/data-flow.md);
   the reasoning is in decisions
   [0005](docs/adr/0005-key-less-identity-only-data-access.md) (no keys),
   [0006](docs/adr/0006-tier-zero-separates-deploying-from-granting.md)
   (who deploys never grants access) and
   [0008](docs/adr/0008-firewalls-with-service-endpoints.md) (firewalls).
3. **Resilience.** The [business impact analysis](compliance/documents/business-impact-analysis.md)
   sets the recovery targets; the [continuity plan](compliance/documents/plan-bcdr.md)
   meets them; the [disaster recovery runbook](docs/03-dr-runbook.md)
   records the drills.
4. **Compliance as code.** One [control catalog](compliance/controls/README.md)
   keyed to NIST SP 800-53, mapped to every framework through the
   publishers' own crosswalks. The Statement of Applicability, system
   security plan and framework matrices are generated on every merge and
   stored write-once in two regions ([how it works](compliance/README.md)).
5. **Governance and risk.** The [risk register](compliance/documents/risk-register.md),
   the [organization and separation of duties](compliance/documents/organization-roles.md),
   and the [incident response plan](compliance/documents/plan-incident-response.md)
   with its [first tabletop exercise](compliance/incidents/2026-10-15-tabletop-wrong-matter.md).

The evidence site itself is private. A reviewer can be given a read-only
link that expires within 7 days.

## What it demonstrates

| Cloud infrastructure | Governance, risk and compliance |
|---|---|
| Terraform at scale: separate roots per region and tier, promotion through dev, test and production | Thirteen frameworks from one control catalog, statuses computed from official crosswalks |
| Azure DevOps pipelines on Managed DevOps Pools, with a scanned golden image and managed identities | Policies, standards and plans written for a defined business, each approved and reviewed yearly |
| Least privilege: a custom deployer role, an attribute-based condition on state, just-in-time access through Privileged Identity Management | Risk register as code with an enforced appetite; risk acceptances with cost and the fix they would get |
| Network security: deny-by-default firewalls, network security groups, flow logs | Business impact analysis, continuity plan, a tested recovery |
| Resilience: per-region state, geo-restore with a stable DNS alias, drills by pull request | Incident response with notification duties for HIPAA, FERPA, state law and contracts; a recorded tabletop exercise |
| Azure Policy: report-only benchmarks plus deny guardrails, with exemptions that expire | Honest boundaries: what is real versus simulated, and every open gap published |

## Constraints that shaped it

- **The tenant forbids app registrations**, which rules out the usual ways a
  pipeline signs in to Azure ([decision 0002](docs/adr/0002-azure-devops-without-app-registrations.md)).
- **Five allowed regions**, and Azure SQL is unavailable in one of them
  ([roadmap](docs/roadmap.md#subscription-constraints-that-shape-every-stage)).
- **A $100 budget** (one credit for 12 months): backup-and-restore recovery rather than a
  running copy; service endpoints rather than private endpoints; every
  control the budget rules out is priced and recorded with what would be
  done.
- **One person in every role**: separation of duties is enforced between
  *identities* - the pipeline cannot grant itself access - and accepted,
  with compensating controls, between people.

## Architecture decisions

Twelve [architecture decision records](docs/adr/README.md) give the context,
the decision, its cost and the alternatives for each major choice.

## Repository map

| Path | Purpose |
|---|---|
| `terraform/environments/` | Dev, test, prod and prod-dr: thin, near-identical wrappers around the modules ([promotion model](terraform/README.md#the-promotion-model)) |
| `terraform/modules/` | The resource definitions, one module per concern: networking, monitoring, secrets, database, evidence, agent pools |
| `terraform/shared/` | One-per-subscription roots, split by region and tier: state, policy, identity (tier 0), build runners ([details](terraform/shared/README.md)) |
| `azure-pipelines.yml` | The pipeline, generated by `scripts/generate-pipeline.py` |
| `compliance/` | The control catalog, risk register, documents and the tools that check them and build the evidence site |
| `docs/` | Runbooks (setup, break-glass, disaster recovery), the [roadmap](docs/roadmap.md) and the [decision records](docs/adr/README.md) |
| `images/` | The golden agent image (Packer) |
| `brand/` | The company's logo and colors ([brand guide](brand/README.md)) |
| `scripts/` | Pipeline helpers, checks and the pinned toolchain |

## For engineers

1. [CI/CD setup](docs/01-cicd-setup.md) - tooling, the Azure DevOps project,
   the agents and the pipeline.
2. [Shared infrastructure](terraform/shared/README.md) - the
   one-per-subscription roots.
3. [Environments and modules](terraform/README.md) - layout and promotion.
4. [Roadmap](docs/roadmap.md) - what is deployed and what comes next.
5. [Break-glass runbook](docs/02-break-glass.md) - when a region or Azure
   DevOps is down.
6. [Disaster recovery runbook](docs/03-dr-runbook.md) - failover, failback
   and drills, each a pull request.
