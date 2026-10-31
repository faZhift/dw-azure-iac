# System description, boundary and architecture

> **Status: populated** from the deployed system. It changes only through pull requests, in the same PR as the change it describes.

> **Burn-down (BD-A, 2026-10-31; ADR-0016).** This page describes the
> platform as operated through 2026-10-29. Since BD-A, all that runs is the
> public site: prod's App Service app on the Free plan (F1), in
> `rg-iaclab-prod-wus`, serving the final posture and public edition from
> its package. Dev, test and prod-dr are destroyed; so are prod's networks,
> vault, workspace, flow logs, matter account and keys vault. Kept: the
> Terraform state, the write-once evidence and archive accounts (Locked:
> Azure refuses to delete them early), the platform workspace (the app's
> logs and the Activity Log), budgets, policy and the security-change
> alert. Prod's SQL server stays, empty and out of Terraform, until its
> last Locked long-term backup expires on 2026-11-23. The decommission
> record (W-11) lists every resource and its fate.

## 1. System purpose

`azure-iac-lab` is the platform of **DW Security Services, LLC**, a
fictional eDiscovery provider ({{link:ISMS-SCOPE}}): it will collect,
process, host for review and produce clients' electronically stored
information, which - depending on the matter - holds trade secrets,
privileged communications, personal data, protected health information
(HIPAA, as a business associate), student education records (FERPA) or card
numbers (PCI DSS). It is built and operated entirely as code (Terraform)
through an Azure DevOps pipeline. The review application (stage 07) runs in
production on synthetic matters; intake and processing are designed, not
built. No client data is loaded, and all test data is synthetic. A drawn
overview, linked to the decision records, is the architecture page of the
showcase (`docs/architecture.md`).

## 2. Boundary

In scope: everything declared under `terraform/` and deployed by the pipeline
into Azure subscription `00000000-0000-0000-0000-000000000000` (tenant: East
Tennessee State University, ETSU), plus the Azure DevOps project
`ETSU-WATSOND4/dw-azure-iac`, its Managed DevOps Pools (one per region, in
their own virtual networks, from a golden image) and the owner's PC as the
tier-0 agent.

Out of scope (inherited or external): Azure's physical datacenters and
platform services (Microsoft), the ETSU Microsoft Entra ID tenant and its
identity controls (ETSU), the operator's workstation beyond the agent role.
See {{link:STMT-SHARED-RESP}}.

## 3. Regions and why

| Region | Role |
|---|---|
| West US | Primary: dev, prod (test until 2026-10-31, wind-down W-4) |
| Canada Central | Disaster recovery: pre-staged copy of prod, restored on demand |
| North Central US | Terraform state of the region-less roots (a third region); each region also holds its own chain's state and replicas of the others |
| East US, Canada East | Microsoft-managed geo-backup copies (paired regions) |

An ETSU Azure Policy restricts deployments to five regions. Any single region
can be unavailable without blocking changes or recovery ({{link:PLAN-BCDR}}).

## 4. Architecture (per environment)

- **Networks:** a DMZ virtual network and an internal virtual network (app
  and data subnets), peered; network security groups (NSGs) on every subnet
  deny all traffic not explicitly needed, including internet-bound outbound.
- **Compute:** the review app on App Service (Free F1 in prod since W-5,
  2026-10-31, Basic B1 before; none in dev; F1 in test until test was
  destroyed, W-4), with its own user-assigned identity and no secrets.
  Since the wind-down (W-3, 2026-10-30; ADR-0016) prod's app, as test's did,
  serves the bundled synthetic matters from memory and the showcase's final
  posture and public edition from its package: it reaches no database or
  storage and has no VNet integration. Until then it was integrated into
  prod's app subnet, whose NSG allows only SQL and Storage outbound.
  Prod-dr's copy exists only in a drill or failover.
- **Data:** Azure SQL Database (free offer in dev; Basic in prod until W-7,
  2026-10-31, and the free offer in test until W-4);
  Microsoft Entra ID authentication only; TLS 1.2 minimum; prod reached
  through a private endpoint in its data subnet (until W-7), the others from their app
  subnet; the pipeline's agent subnets and the administrator's address are
  the only other callers. Coding, productions and audit events are
  append-only ledger tables (prod's app wrote them until W-3; the database
  was deleted in W-7). Prod's server remains, with no database, until its
  last Locked long-term backup expires (2026-11-23): Azure refuses to
  delete a server that holds one.
- **Matter storage:** one storage account per environment, a container and
  a customer-managed key per matter (keys-only Key Vault), legal holds
  placed by pull request; read-access geo-redundant in prod.
- **Secrets:** Azure Key Vault (RBAC authorization) holding a password-free
  connection string.
- **Monitoring:** Log Analytics workspace, NSG flow logs with traffic
  analytics, a diagnostic setting on every resource ({{link:STD-LOGGING}}).
- **Fixed database address:** DNS alias `sqlalias-iaclab-prod.database.windows.net`,
  moved to Canada Central in a failover.

## 5. Data flows

| Flow | Path | Protection |
|---|---|---|
| Administration | Operator -> Azure Resource Manager (HTTPS) | Entra ID with ETSU MFA; Azure RBAC |
| Deployment | Git -> Azure DevOps -> Managed DevOps Pool (tier 0: the owner's PC) -> Azure | PR review, dry run, approval gates |
| Review | Browser -> App Service (HTTPS, access restrictions); since W-3 the app answers from memory and its package (until then -> SQL by private endpoint and matter storage by service endpoint) | TLS 1.2, persona authorization on the server, a sandbox per session |
| Database access | App subnet / admin IP -> SQL (TCP 1433) | TLS 1.2, Entra ID, firewall + VNet rule |
| Logs | Every resource -> Log Analytics | Azure backbone, RBAC |
| Backups | SQL -> Microsoft-managed geo-redundant storage | Platform encryption |
| State | Pipeline -> each chain's home state account (West US, Canada Central; North Central US for region-less roots) -> replicas in the other two regions | Identity-only access, versioning, delete locks |

## 6. Components

The authoritative, always-current list is {{link:GEN-INVENTORY}}.
