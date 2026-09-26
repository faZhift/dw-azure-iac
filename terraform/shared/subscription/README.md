# terraform/shared/subscription — subscription-wide settings

One of the four shared roots (see [../README.md](../README.md)).
Subscription-wide settings that belong to **no region**, so no single
region's outage blocks changing them:

| Resource | Name | What it does |
|---|---|---|
| Cost budget | `budget-iaclab-monthly` | Emails at 50%, 80%, 90% of $100/month actual spend |
| Activity Log diagnostic setting | `activity-log-to-log-iaclab-platform-wus` | Sends the subscription's Activity Log (every create, change, delete and role assignment, by whom) to the platform workspace |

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

The recipient address is **not in the repo**: it's in
the secret pipeline variable `BUDGET_ALERT_EMAILS` (**Pipelines → the
pipeline → Edit → Variables**; value in Terraform list form, e.g.
`["you@example.com"]`), which the pipeline passes in as
`TF_VAR_budget_alert_emails`. For a local plan, `budget.auto.tfvars` in
this folder does the same job: git ignores it (`*.tfvars`) and Terraform
loads it automatically. On a fresh PC, copy `example.tfvars` to
`budget.auto.tfvars` and fill in the address before running `plan` -
without it, the plan stops with a message saying so.

