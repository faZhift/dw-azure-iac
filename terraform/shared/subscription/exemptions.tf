# ---------------------------------------------------------------------
# Accepted policy findings (roadmap C4 "triage of the C2 findings";
# owner's decisions 2026-10-08). The ten report-only initiatives in
# main.tf are Microsoft's complete checklists; some of their checks are
# blocked by budget or by the organization (ETSU's tenant), or legacy
# checks that look for an older shape of something we do another way.
# Design trade-offs are NOT waived here: they get fixed (owner's rule,
# 2026-10-08 - best practice wherever it's feasible), unless the owner
# explicitly deferred the fix ("deferred-*" groups, reason given).
#
# Every reason follows the same four parts (owner's standard): the
# best-practice fix, its cost, the blocker, and when it's revisited - in at most
# 512 characters (Azure's limit on an exemption's description). Each such check is
# recorded here as an Azure Policy EXEMPTION with a category and a reason:
#
#   Waiver    - we don't meet the check and accept the risk (reason given)
#   Mitigated - the check's intent is met another way (reason given)
#
# The portal and GEN-POLICY then show "Exempt" with the reason instead of
# non-compliant, so anything NEW that fails still stands out. Same idea as
# the "#checkov:skip=ID:reason" comments, one layer up.
#
# How it's built: each group lists policy DEFINITION ids. For every
# initiative that contains one of them, one exemption named
# ex-iaclab-<group>-<initiative> covers exactly those checks (an
# initiative can hold the same definition several times, e.g. one per
# activity-log operation - all of its references are included). Groups
# with resource_groups are scoped to those resource groups only, so the
# same check stays measured everywhere else (prod).
#
# The same decisions also cover "ASC Default" (assignment
# SecurityCenterBuiltIn: the Microsoft cloud security benchmark, which
# Microsoft Defender for Cloud assigns to every subscription itself - not
# created here, so it's referred to by ID). Its findings are the same
# budget, organizational and legacy checks, and without the exemptions it
# showed them a second time (17% compliant; owner, 2026-10-14). Its
# exemptions are named ex-iaclab-<group>-mcsb.
#
# Every exemption expires on exemption_expiry: the annual review renews
# them by PR (new date) or lets them lapse, so nothing is waived forever.
# A group may set its own, shorter expires_on (owner-count-measurement).
#
# Exemptions cost nothing and have no log categories: their creation,
# change and deletion reach the Activity Log (Administrative, Policy).
# ---------------------------------------------------------------------

locals {
  # Annual re-review (REG-RISK-ACCEPT). Renew by PR before this date.
  exemption_expiry = "2027-10-08T00:00:00Z"

  exemption_groups = {
    # Owner, 2026-10-28: a short exemption, not the annual one - the check
    # is met and only its measurement is broken; the expiry puts it back
    # in front of the nightly policy check in 14 days.
    "owner-count-measurement" = {
      category   = "Mitigated"
      expires_on = "2026-11-11T00:00:00Z"
      reason     = "Intent met, measurement broken (Mitigated): the subscription has one Owner (RBAC checked 2026-10-28) and Defender for Cloud's own assessment of this check is Healthy. The policy reads Azure Resource Graph's security table, empty for this subscription since about 2026-10-27, so it can't find that assessment. Cost: $0. Blocker: Azure platform data. Revisit: expires 2026-11-11, then measured again."
      policies = [
        "4f11b553-d42e-4e3a-89be-32ca364cad4c", # A maximum of 3 owners should be designated for your subscription
      ]
    }
    "budget-defender" = {
      category = "Waiver"
      reason   = "Best practice: Microsoft Defender for Cloud plans on every resource type. Cost: Key Vault about $1/month (4 vaults), Resource Manager about $5/month, SQL about $15/server/month, Storage about $10/account/month, CSPM about $5/resource/month. Blocker: budget (owner declined 2026-10-08); would be implemented if budget allowed, Key Vault and Resource Manager first. Revisit: annual review."
      policies = [
        "a1181c5f-672a-477a-979a-7d58aa086233", # Security Center standard pricing tier should be selected
        "2913021d-f2fd-4f3d-b958-22354e2bdbcb", # Defender for App Service
        "7fe3b40f-802b-4cdd-8bd4-fd799c948cc2", # Defender for Azure SQL Database servers
        "0e6763cc-5078-4e64-889d-ff4d9a839047", # Defender for Key Vault
        "c3d20c29-b36d-48fe-808b-99a87530ad99", # Defender for Resource Manager
        "6581d072-105e-4418-827f-bd446d56421b", # Defender for SQL servers on machines
        "abfb4388-5bf4-4ad7-ba82-2cd2f41ceae9", # Defender for SQL on unprotected Azure SQL servers
        "0a9fbe0d-c5c4-4da8-87d8-f4fd77338835", # Defender for open-source relational databases
        "4da35fc9-c9e7-4960-aec9-797fe7d9051d", # Defender for servers
        "1f90fc71-a595-4066-8974-d4d0802e8ef0", # Defender CSPM (Cloud Security Posture Management)
        "7926a6d1-b268-4586-8197-e8ae90c877d7", # Defender for APIs
        "adbe85b5-83e6-4350-ab58-bf3a4f736e5e", # Defender for Azure Cosmos DB
        "1c988dd6-ade4-430f-a608-2a3e5b0a6d38", # Defender for Containers
        "640d2586-54d2-465f-877f-9ffc1d2109f4", # Defender for Storage
        "ef2a8f2a-b3d9-49cd-a8a8-9a3aaaf647d9", # SQL vulnerability assessment (needs Defender for SQL)
        "feedbf84-6b99-488c-acc2-71c829aa5ffc", # SQL vulnerability findings resolved (needs Defender for SQL)
      ]
    }

    "budget-network" = {
      category = "Waiver"
      reason   = "Best practice: DDoS (Distributed Denial of Service) Network Protection and private endpoints for storage, Key Vault and SQL. Cost: DDoS about $2,900/month; private endpoints about $7.30 each, roughly $120/month in total. Blocker: budget (one $100 credit for 12 months); would be implemented if budget allowed. Revisit: annual review."
      policies = [
        "a7aca53f-2ed4-4466-a25e-0b45ade68efd", # Azure DDoS Protection should be enabled
        "6edd7eda-6dd8-40f7-810d-67160c639cd9", # Storage accounts should use private link
        "a6abeaec-4d90-4a02-805f-6b26c4d3fbe9", # Key Vaults should use private link
        "7698e800-9299-47a6-b3b6-5a0fee576eed", # Private endpoint connections on Azure SQL Database
      ]
    }

    "budget-private-access" = {
      category = "Waiver"
      reason   = "Best practice: private endpoints, public access off, no public IP rule. Since stage 08f (2026-10-14) every storage account and Key Vault denies all networks but the agent subnets, the owner's PC and trusted services, so those checks are measured. Remaining: SQL and Log Analytics public endpoints (firewalled; Entra ID only) and the owner's storage IP rule (tier 0, break-glass). Cost: about $7.30 per private endpoint plus a VPN for the PC, roughly $150+/month. Blocker: budget. Revisit: annual review."
      policies = [
        "1b8ca024-1d5c-4dec-8995-b1a932b41780", # Public network access on Azure SQL Database
        "6c53d030-cc64-46f0-906d-2bc061cd1334", # Log Analytics public ingestion and query
        "2a1a9cdf-e04d-429a-8416-3bfb72a1b26f", # Storage network access via virtual network rules only (the owner's IP rule)
      ]
    }



    "scope-nonprod-backup" = {
      category        = "Waiver"
      reason          = "Best practice: long-term geo-redundant backups for databases holding real data - prod has them (weekly 4 weeks, monthly 12 months) and stays measured. Cost avoided: LTR storage for dev and test. Blocker: none needed - dev and test hold no real data and are rebuilt from code (standard enterprise scoping). Revisit: annual review."
      resource_groups = ["rg-iaclab-dev-wus", "rg-iaclab-test-wus"]
      policies = [
        "d38fc420-0735-4ef3-ac11-c806f651a570", # Long-term geo-redundant backup for Azure SQL Databases
      ]
    }


    "deferred-keyvault" = {
      category = "Waiver"
      reason   = "Best practice: an expiry date on every secret, with a near-expiry alert. Cost: $0. Blocker: deferred by the owner (2026-10-08); secrets rotate by PR meanwhile (prod-secrets.json versions), and a declared secret with no value fails the pipeline. Revisit: annual review."
      policies = [
        "98728c90-32c7-4049-8429-847dc0f4fe37", # Key Vault secrets should have an expiration date
      ]
    }

    "scope-nonprod-keyvault-purge" = {
      category        = "Waiver"
      reason          = "Best practice: purge protection on every vault - prod and prod-dr have it (2026-10-13) and stay measured. Cost avoided: none in dollars; purge protection can never be turned off, and dev and test are torn down and rebuilt from code, which it would block for the 90-day retention. Blocker: none needed - dev and test hold no real secrets (standard enterprise scoping). Revisit: annual review."
      resource_groups = ["rg-iaclab-dev-wus", "rg-iaclab-test-wus"]
      policies = [
        "0b60c0b2-2dc2-4e1c-b5c9-abbed971de53", # Key vaults should have deletion protection enabled
      ]
    }

    "deferred-encryption" = {
      category = "Waiver"
      reason   = "Best practice: customer-managed keys (CMK) in Key Vault for storage, SQL, saved queries and agent image disks, plus infrastructure (double) encryption. Cost: about $1-3/month in key operations; infrastructure encryption only at account creation (rebuild). Blocker: deferred by the owner (2026-10-08) to a later phase (CMK needs purge protection on the key's vault: on in prod and prod-dr since 2026-10-13). Microsoft-managed AES-256 keys encrypt all data at rest meanwhile. Revisit: annual review."
      policies = [
        "0a370ff3-6cab-4e85-8995-295fd854c5b8", # SQL servers customer-managed keys
        "6fac406b-40ca-413b-bf8e-0bf964659c25", # Storage customer-managed keys
        "4733ea7b-a883-42fe-8cac-97454c2a9e4a", # Storage infrastructure encryption
        "fa298e57-9444-42ba-bf04-86e8470e32c7", # Saved queries in a customer storage account
        "702dd420-7fcc-42c5-afe8-4026edd20fe0", # OS and data disks with a customer-managed key (the agent image versions in the galleries)
      ]
    }

    "mitigated-custom-roles" = {
      category = "Mitigated"
      reason   = "Intent met another way (Mitigated). Custom roles must be rare, reviewed exceptions. These six exist because every built-in role was broader than needed: role-iaclab-pipeline-deployer, -pipeline-locks, -tier0-state, -mdp-subnet-join (re-approved in the access review of 2026-10-14) and, since stage 07, -matter-loader and -review-app (due at the next review). Each is defined in Terraform (tier 0, shared/identity) and changes only by reviewed PR. Cost: $0. Revisit: each access review."
      policies = [
        "a451c1ef-c6ca-483d-87ed-f49761e3ffb5", # Audit usage of custom RBAC roles
      ]
    }

    "org-ownership" = {
      category = "Waiver"
      reason   = "Best practice: at least two owners, one an emergency-access (break-glass) account. Cost: $0. Blocker: organization - only ETSU creates accounts in its tenant. Meanwhile every change goes through PRs and the pipeline, and the security-change alert reports any role change. Revisit: annual review or if ETSU provides an account."
      policies = [
        "09024ccc-0c5f-475e-9457-b7c0d9ed487b", # More than one owner assigned to your subscription
      ]
    }

    "org-tenant-accounts" = {
      category = "Waiver"
      reason   = "Best practice: no guest or blocked accounts with access. Cost: $0. Blocker: organization - these are ETSU tenant administrators inherited from the tenant root, outside this subscription's control (accepted exception GAP-AC-ROOT-ACCESS, REG-RISK-ACCEPT). The security-change alert and quarterly access review compensate. Revisit: quarterly access review."
      policies = [
        "0cfea604-3201-4e14-88fc-fae4c427a6c5", # Blocked accounts with owner permissions
        "8d7e1fde-fe26-4b5f-8108-f8e432cbc2be", # Blocked accounts with read and write permissions
        "339353f6-2387-4a45-abe4-7f529d121046", # Guest accounts with owner permissions
        "e9ac8f8e-ce22-4355-8f04-99b911d6be52", # Guest accounts with read permissions
        "94e1c2ac-cbbe-4cac-a2b5-389c812dee87", # Guest accounts with write permissions
      ]
    }

    # rg-iaclab-prod-cnc: the cold DR app (PR 07-9), which exists only in a
    # drill or failover - its first drill showed it uncovered.
    "org-app-registrations" = {
      category        = "Waiver"
      reason          = "Best practice: App Service authentication (Easy Auth) with an Entra app registration. Cost: $0. Blocker: organization - ETSU's tenant forbids app registrations. Meanwhile the review apps admit only the owner's address and the agent subnet, decide every access on the server (the ethical wall, tested each build), log every event, and administration uses Entra MFA and just-in-time roles. Revisit: annual review or if ETSU allows a registration."
      resource_groups = ["rg-iaclab-test-wus", "rg-iaclab-prod-wus", "rg-iaclab-prod-cnc"]
      policies = [
        "95bccee9-a7f8-4bec-9ee9-62c3473701fc", # App Service apps should have authentication enabled
      ]
    }

    "scope-test-app-network" = {
      category        = "Waiver"
      reason          = "Best practice: App Service apps send their traffic through a virtual network. Prod's review app does (VNet integration, subnet-app) and stays measured. Cost avoided: B1 instead of F1 for test, about $13/month. Blocker: none needed - test's app runs on the free F1 tier, which has no VNet integration, and holds synthetic data only (design decision D5). Revisit: annual review."
      resource_groups = ["rg-iaclab-test-wus"]
      policies = [
        "2d21331d-a4c2-4def-a9ad-ee4e1e023beb", # App Service apps should use a virtual network service endpoint
      ]
    }

    # Not exempted here: "Configure Azure Activity logs to stream to
    # specified Log Analytics workspace" (2465583e), DeployIfNotExists,
    # assigned by ETSU on a management group above this subscription. It
    # isn't one of our pa-iaclab-* assignments (GEN-POLICY doesn't count
    # it, nor does the nightly policy check), and exempting the
    # organization's assignment isn't ours to do. Our own diagnostic
    # setting already streams every Activity Log category to
    # log-iaclab-platform-wus for 365 days (legacy-activity-log, below).
    "legacy-activity-log" = {
      category = "Mitigated"
      reason   = "Intent met another way (Mitigated). These checks look for retired log profiles and one alert per operation. Here a diagnostic setting streams every Activity Log category to log-iaclab-platform-wus (365 days), and alert-iaclab-security-changes covers the administrative, security and policy operations in one rule; the Security and Audit solution is deprecated. Cost: $0. Revisit: annual review."
      policies = [
        "b02aacc0-b073-424e-8298-42b22829ee0a", # Activity log retained for at least one year
        "b954148f-4c11-4c38-8221-be76711e194a", # Activity log alert for Administrative operations
        "c5447c04-a4d7-4ba8-a263-c9ee321a6858", # Activity log alert for Policy operations
        "3b980d31-7904-4bb7-8575-5665739a8052", # Activity log alert for Security operations
        "1a4e592a-6a6e-44a5-9814-e36264ca96e7", # Log profile categories write, delete, action
        "41388f1c-2db0-4c25-95b2-35d7f5ccbfa9", # Collect activity logs from all regions (log profile)
        "7796937f-307b-4598-941c-67d3a05ebfe7", # Subscription should have a log profile
        "3e596b57-105f-48a6-be97-03e9243bad6e", # Security and Audit solution must be deployed
      ]
    }

    "legacy-network" = {
      category = "Mitigated"
      reason   = "Intent met another way (Mitigated). Virtual network flow logs (365 days in prod) replace the retired NSG flow logs; Network Watcher runs in every used region under Terraform-managed resource groups; every subnet has an NSG (verified 2026-10-08) - that finding is a Defender assessment that never ran. Cost: $0. Revisit: annual review."
      policies = [
        "c251913d-7d24-4958-af87-478ed3b9ba41", # Flow logs for every network security group
        "b6e2945c-0b7b-40f5-9233-7a5323b5cdc6", # Network Watcher should be enabled
        "e71308d3-144b-4262-b144-efdc3cc90517", # Subnets associated with a Network Security Group
      ]
    }
  }
}

locals {
  # Every initiative the exemptions apply to, with its assignment: our ten
  # report-only assignments (main.tf) plus Defender for Cloud's own.
  exempted_initiatives = merge(
    { for k, i in local.audit_initiatives : k => { id = i.id, assignment_id = azurerm_subscription_policy_assignment.audit[k].id } },
    {
      "mcsb" = {
        id            = "1f3afdf9-d0c9-4c3d-847f-89da613e70a8" # Microsoft cloud security benchmark (ASC Default)
        assignment_id = "${data.azurerm_subscription.current.id}/providers/Microsoft.Authorization/policyAssignments/SecurityCenterBuiltIn"
      }
    },
  )
}

# Each initiative's member policies, to find which references to exempt.
data "azurerm_policy_set_definition" "audit" {
  for_each = local.exempted_initiatives
  name     = each.value.id
}

locals {
  # "<group>-<initiative>" => the initiative's reference ids for that
  # group's policies; pairs with no match are dropped.
  exemptions = {
    for pair in flatten([
      for g, group in local.exemption_groups : [
        for i, initiative in local.exempted_initiatives : {
          key        = "${g}-${i}"
          group      = g
          initiative = i
          refs = [
            for r in data.azurerm_policy_set_definition.audit[i].policy_definition_reference :
            r.reference_id if contains(group.policies, lower(basename(r.policy_definition_id)))
          ]
        }
      ]
    ]) : pair.key => pair if length(pair.refs) > 0
  }

  subscription_exemptions = { for k, e in local.exemptions : k => e if length(lookup(local.exemption_groups[e.group], "resource_groups", [])) == 0 }

  resource_group_exemptions = merge([
    for k, e in local.exemptions : {
      for rg in lookup(local.exemption_groups[e.group], "resource_groups", []) : "${k}/${rg}" => merge(e, { name = k, resource_group = rg })
    }
  ]...)
}

resource "azurerm_subscription_policy_exemption" "accepted" {
  for_each = local.subscription_exemptions

  name                            = "ex-iaclab-${each.key}"
  subscription_id                 = data.azurerm_subscription.current.id
  policy_assignment_id            = local.exempted_initiatives[each.value.initiative].assignment_id
  policy_definition_reference_ids = each.value.refs
  exemption_category              = local.exemption_groups[each.value.group].category
  display_name                    = "${local.exemption_groups[each.value.group].category}: ${each.value.group}"
  description                     = local.exemption_groups[each.value.group].reason
  expires_on                      = lookup(local.exemption_groups[each.value.group], "expires_on", local.exemption_expiry)
}

resource "azurerm_resource_group_policy_exemption" "accepted" {
  for_each = local.resource_group_exemptions

  name                            = "ex-iaclab-${each.value.name}"
  resource_group_id               = "${data.azurerm_subscription.current.id}/resourceGroups/${each.value.resource_group}"
  policy_assignment_id            = local.exempted_initiatives[each.value.initiative].assignment_id
  policy_definition_reference_ids = each.value.refs
  exemption_category              = local.exemption_groups[each.value.group].category
  display_name                    = "${local.exemption_groups[each.value.group].category}: ${each.value.group}"
  description                     = local.exemption_groups[each.value.group].reason
  expires_on                      = lookup(local.exemption_groups[each.value.group], "expires_on", local.exemption_expiry)
}

# ---------------------------------------------------------------------
# One resource, one check (owner, 2026-10-21): HITRUST/HIPAA's "Audit
# diagnostic setting for selected resource types" wants a diagnostic
# setting with logs on every resource of its listed types. A network
# interface has no log categories at all (metrics only), so prod's SQL
# private endpoint's interface can never pass. Exempted on that interface
# alone - the check still covers everything else. Its traffic is logged
# by the VNet flow logs and SQL auditing.
# ---------------------------------------------------------------------
resource "azurerm_resource_policy_exemption" "pe_nic_no_log_categories" {
  name                            = "ex-iaclab-nic-no-log-categories-hipaa-hitrust"
  resource_id                     = "${data.azurerm_subscription.current.id}/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.Network/networkInterfaces/nic-pe-sql-iaclab-prod-wus"
  policy_assignment_id            = azurerm_subscription_policy_assignment.audit["hipaa-hitrust"].id
  policy_definition_reference_ids = ["auditDiagnosticSetting"]
  exemption_category              = "Mitigated"
  display_name                    = "Mitigated: nic-no-log-categories"
  description                     = "Intent met another way (Mitigated). The check wants a diagnostic setting with logs; a network interface has no log categories (metrics only, kept free 93 days by Azure Monitor). The private endpoint's traffic is recorded by the VNet flow logs and SQL auditing, both 365 days. Cost: $0. Revisit: annual review."
  expires_on                      = local.exemption_expiry
}
