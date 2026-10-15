# System description, boundary and architecture

> **Status: populated** from the deployed system. It changes only through pull requests, in the same PR as the change it describes.

## 1. System purpose

`azure-iac-lab` is the platform of **DW Security Services, LLC**, a
fictional eDiscovery provider ({{link:ISMS-SCOPE}}): it will collect,
process, host for review and produce clients' electronically stored
information, which - depending on the matter - holds trade secrets,
privileged communications, personal data, protected health information
(HIPAA, as a business associate), student education records (FERPA) or card
numbers (PCI DSS). It is built and operated entirely as code (Terraform)
through an Azure DevOps pipeline. The review and processing application is
built in stage 07; no client data is loaded, and all test data is
synthetic.

## 2. Boundary

In scope: everything declared under `terraform/` and deployed by the pipeline
into Azure subscription `00000000-0000-0000-0000-000000000000` (tenant: East
Tennessee State University, ETSU), plus the Azure DevOps project
`ETSU-WATSOND4/dw-azure-iac` and its self-hosted build agent.

Out of scope (inherited or external): Azure's physical datacenters and
platform services (Microsoft), the ETSU Microsoft Entra ID tenant and its
identity controls (ETSU), the operator's workstation beyond the agent role.
See {{link:STMT-SHARED-RESP}}.

## 3. Regions and why

| Region | Role |
|---|---|
| West US | Primary: dev, test, prod |
| Canada Central | Disaster recovery: pre-staged copy of prod, restored on demand |
| North Central US | Terraform state of the region-less roots (a third region); each region also holds its own chain's state and replicas of the others |
| East US, Canada East | Microsoft-managed geo-backup copies (paired regions) |

An ETSU Azure Policy restricts deployments to five regions. Any single region
can be unavailable without blocking changes or recovery ({{link:PLAN-BCDR}}).

## 4. Architecture (per environment)

- **Networks:** a DMZ virtual network and an internal virtual network (app
  and data subnets), peered; network security groups (NSGs) on every subnet
  deny all traffic not explicitly needed, including internet-bound outbound.
- **Data:** Azure SQL Database (Basic in prod, free offer in dev/test);
  Microsoft Entra ID authentication only; TLS 1.2 minimum; reachable only
  from the app subnet and the administrator's current IP address.
- **Secrets:** Azure Key Vault (RBAC authorization) holding a password-free
  connection string.
- **Monitoring:** Log Analytics workspace, NSG flow logs with traffic
  analytics, a diagnostic setting on every resource ({{link:STD-LOGGING}}).
- **Fixed database address:** DNS alias `sqlalias-iaclab-prod.database.windows.net`,
  moved to Canada Central in a failover.

## 5. Data flows

| Flow | Path | Protection |
|---|---|---|
| Administration | Operator → Azure Resource Manager (HTTPS) | Entra ID with ETSU MFA; Azure RBAC |
| Deployment | Git → Azure DevOps → self-hosted agent → Azure | PR review, dry run, approval gate |
| Database access | App subnet / admin IP → SQL (TCP 1433) | TLS 1.2, Entra ID, firewall + VNet rule |
| Logs | Every resource → Log Analytics | Azure backbone, RBAC |
| Backups | SQL → Microsoft-managed geo-redundant storage | Platform encryption |
| State | Pipeline → each chain's home state account (West US, Canada Central; North Central US for region-less roots) → replicas in the other two regions | Identity-only access, versioning, delete locks |

## 6. Components

The authoritative, always-current list is {{link:GEN-INVENTORY}}.
