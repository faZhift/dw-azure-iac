# terraform/shared/subscription — subscription-wide settings

One of the shared roots (see [../README.md](../README.md)).
Subscription-wide settings that belong to **no region**, so no single
region's outage blocks changing them:

| Resource | Name | What it does |
|---|---|---|
| Cost budget | `budget-iaclab-subscription` | Emails at 70%, 80%, 90%, 95% of the $100 credit (one for 12 months), actual spend |
| Cost budget | `budget-iaclab-monthly` | The run-rate tripwire: emails at 50%, 80%, 90% of $5 a month actual spend |
| Activity Log diagnostic setting | `activity-log-to-log-iaclab-platform-wus` | Sends the subscription's Activity Log (every create, change, delete and role assignment, by whom) to the platform workspace |
| 10 report-only policy assignments | `pa-iaclab-audit-*` | Measure the subscription against CIS Azure, NIST CSF, ISO 27001/27002/27017, NIST 800-53/800-171, SOC 2, PCI DSS and HITRUST/HIPAA (see below) |
| 2 resource provider registrations | `Microsoft.DevOpsInfrastructure`, `Microsoft.DevCenter` | Lets the subscription use Managed DevOps Pools (Azure-hosted pipeline agents that exist only while a job runs) - see `resource-providers.tf` |

The Activity Log setting refers to the workspace (in [`../wus`](../wus/README.md))
by its resource ID as a string, so planning this root never reads West US.

| Activity Log categories sent | Left out, and why |
|---|---|
| Administrative, Security, Policy, ServiceHealth, Alert | Autoscale, Recommendation, ResourceHealth - low value here |

Ingesting the Activity Log into Log Analytics is free. Budgets offer no
diagnostic setting; budget changes appear in the Activity Log.

## Cost budget

`budget-iaclab-monthly` watches the whole subscription's **actual**
spend against $100 per calendar month and emails when it reaches 50%,
80% and 90% (no forecast alerts - a deliberate choice). It only alerts;
it never stops or deletes anything. Azure evaluates spend about once a
day, so an email can lag the spend by up to a day. Emails come from
`azure-noreply@microsoft.com` - allow-list it so they don't land in
spam.

The owner's contact details are **not in the repo**: they're secret
variables in the Azure DevOps variable group **`vg-iaclab-contacts`**
(**Pipelines → Library**; set-up steps in
[docs/01-cicd-setup.md](../../../docs/01-cicd-setup.md), Step 8):
`OWNER_ALERT_EMAILS` (plain text, comma-separated, e.g. `you@example.com`) and
`SECURITY_CONTACT_PHONE` (international format, e.g. `+14235550100`). Only
this root's stages link the group; the pipeline passes them in as
`TF_VAR_owner_alert_emails` and `TF_VAR_security_contact_phone`, both
`sensitive`, so plans and logs never show them. Without them, the plan
stops with a message saying which is missing. `example.tfvars` shows the
format only.


## Compliance measurement (report-only policy assignments)

Ten of Microsoft's built-in regulatory-compliance initiatives are assigned
to the subscription with **enforcement off** (`enforce = false`, i.e.
`DoNotEnforce`). They evaluate every resource continuously and report per
framework control. They never deny, deploy or modify anything, and cost
nothing for Azure resources. Results: Azure portal → Policy → Compliance, and
(from phase C3) the published compliance evidence.

| Assignment | Framework | Managed identity |
|---|---|---|
| `pa-iaclab-audit-cis-azure-2-0-0` | CIS Microsoft Azure Foundations Benchmark v2.0.0 | - |
| `pa-iaclab-audit-nist-csf-2-0` | NIST CSF 2.0 | - |
| `pa-iaclab-audit-iso27001-2022` | ISO/IEC 27001:2022 | - |
| `pa-iaclab-audit-iso27002-2022` | ISO/IEC 27002:2022 | - |
| `pa-iaclab-audit-iso27017-2015` | ISO/IEC 27017:2015 | - |
| `pa-iaclab-audit-nist-800-53-r5` | NIST SP 800-53 Rev. 5 | yes, no roles |
| `pa-iaclab-audit-nist-800-171-r3` | NIST SP 800-171 Rev. 3 | - |
| `pa-iaclab-audit-soc2-type2` | SOC 2 Type 2 | - |
| `pa-iaclab-audit-pci-dss-4-0-1` | PCI DSS v4.0.1 | yes, no roles |
| `pa-iaclab-audit-hipaa-hitrust` | HITRUST/HIPAA | yes, no roles |

Three initiatives contain a few deploy/modify policies, so Azure requires
their assignments to have a managed identity. It is given **no roles**, so
with enforcement off it can't change anything. Its location (`westus`) is
metadata only; policy evaluation is global and survives any region outage.

To make a rule *enforcing* later: only after the environment passes it, by
PR, one rule at a time (for example, a separate assignment of that single
policy with enforcement on).
