# Design: the public edition

> **Status: TABLED by the owner (2026-10-16)** until the platform is complete and ready to show employers - the budget goes to closing gaps and stage 07 first. Draft; nothing here is built until the
> design is approved. **Pre-approved by the owner (2026-10-17):** decision D1 (test on Free F1, only
> production on Basic B1), the names in section 4 and the diagnostic categories in section 6.
>
> **Refresh before approval:** the run rate and cost (section 13) predate the write-once archives and
> per-GB log export billing; production diagnostic settings also send to the archives (PR 131); the
> pull requests follow the change management process once it lands.

## 1. Goal

Anyone can visit one public website and:

1. **Take the walkthrough**: the front-door README, the five-minute tour and
   the architecture decision records.
2. **Read any compliance document**: every policy, plan, register and
   generated matrix, in the DW brand.
3. **Use the mock review platform**: pick a persona and try the controls
   for themselves, with no account.

All code is also published to the owner's GitHub account.

**Owner decisions already made (2026-10-16):** cold standby; the domain is
decided later; GitHub gets one snapshot commit per merged pull request; the
company name stays, with a "not affiliated" disclaimer.

## 2. Pre-flight results that shape the design

| Finding | Consequence |
|---|---|
| Azure Static Web Apps is not offered in any of the five allowed regions | Host on **App Service** |
| App Service Basic B1 (Linux) is offered in all five, at $13.14 a month | B1 where the web tier must match production; Free F1 where it need not |
| **Run-from-package is not supported for Python apps** | Write the apps in **Node.js (TypeScript)**: each deploy is a read-only package that the app loads with its own identity, and the Kudu deployment site (SCM) can be closed completely |
| It is not documented whether the package download goes through the app's network integration when the storage firewall denies by default | **Proven first with a canary** in test (section 7); a documented fallback exists |
| The free managed certificate works on a subdomain pointed at Traffic Manager, not on a bare root domain | The custom domain, when chosen, is a subdomain such as `dw.<your-domain>` |
| `subnet-app` in production is empty | Delegated to App Service in place; no other subnet needed |
| All 327 commits carry two real author email addresses | Never publish the Azure DevOps history; GitHub receives snapshots only |
| `compliance/sources/` holds licensed standards; CIS forbids third-party hosting | Never published, to GitHub or to the site |
| CIS recommendation titles are verbatim in the catalog | The public site shows control IDs only for licensed frameworks |
| A real "DW Security Services" exists (Ontario) | "Not affiliated" disclaimer on every public page; the domain must not look like an official company domain |

## 3. Architecture

```
                   (later: custom domain dw.<your-domain>, subdomain)
                                     |
            +------------------------+------------------------+
            | West US - production   |   Canada Central - DR  |
            |                        |   (cold: created by a  |
            |  asp-iaclab-prod-wus   |    failover PR)        |
            |  (Basic B1, Linux)     |                        |
            |   app-iaclab-site-...  |   same, -cnc           |
            |   app-iaclab-review-.. |                        |
            |        | VNet integration (subnet-app)          |
            |        v                                        |
            |  SQL (existing) - matter storage - packages     |
            +-------------------------------------------------+
```

- **One App Service plan per environment, two apps on it:** the public site
  (static pages served by a small Node.js server) and the mock review
  platform. Two apps on one plan cost the same as one.
- **Deploys are packages, not file copies:** the pipeline builds each app,
  uploads a zip to a key-less package storage account, and points the app
  at it (`WEBSITE_RUN_FROM_PACKAGE`). The app loads it with its own
  system-assigned identity, read-only. **No publishing passwords, no FTP, no
  Kudu site.**
- **Network:** each app's outbound traffic goes through `subnet-app` (VNet
  integration, all traffic routed), so SQL and storage keep denying
  everything but named subnets. Inbound is public by design.
- **Cold standby:** prod-dr declares the same web tier, created only when
  `dr_mode` is `drill` or `failover`, exactly like its database. A drill
  measures how long the public site takes to come back.

### Environments

| Environment | Plan | Why |
|---|---|---|
| dev | **Free F1**, $0 | Fast feedback |
| test | **Free F1**, $0 | Pre-production checks of the build and the pages; not a load test |
| prod | **Basic B1**, $13.14 | Production |
| prod-dr | Basic B1, created only in a drill or failover | Cold standby |

**Decision D1 (owner, 2026-10-17): test on F1, only production on B1.**
What follows from it:

- F1 has no VNet integration, so dev's and test's data services admit
  App Service's published outbound addresses instead of `subnet-app` - a
  reviewed difference from production. The VNet-integration policy
  finding is exempted for dev and test.
- The package canary (section 7) cannot run in test: **production's first
  deploy is the canary**, made before anything is public, so a failure
  reaches no visitor.
- F1's limits (60 CPU minutes a day, 1 GB memory, no Always On) are
  acceptable for pre-production checks.
- **Pre-flight check:** whether Azure limits Free Linux plans per region
  per subscription (dev and test are both in West US).

## 4. Names (pre-approved by the owner, 2026-10-17)

| Resource | dev | test | prod | prod-dr (cold) |
|---|---|---|---|---|
| App Service plan | `asp-iaclab-dev-wus` (F1) | `asp-iaclab-test-wus` (F1) | `asp-iaclab-prod-wus` (B1) | `asp-iaclab-prod-cnc` (B1) |
| Public site app | `app-iaclab-site-dev-wus` | `app-iaclab-site-test-wus` | `app-iaclab-site-prod-wus` | `app-iaclab-site-prod-cnc` |
| Mock review platform app | `app-iaclab-review-dev-wus` | `app-iaclab-review-test-wus` | `app-iaclab-review-prod-wus` | `app-iaclab-review-prod-cnc` |
| Package storage account | `stiaclabpkgdevwus` | `stiaclabpkgtestwus` | `stiaclabpkgprodwus` | `stiaclabpkgprodcnc` |
| Package container | `packages` | `packages` | `packages` | `packages` |
| Matter storage (stage 07) | `stiaclabmatterdevwus` | `stiaclabmattertestwus` | `stiaclabmatterprodwus` | none (reads prod's geo-redundant copy) |
| Diagnostic settings | `diag-to-log-iaclab-dev-wus` | `diag-to-log-iaclab-test-wus` | `diag-to-log-iaclab-prod-wus` | `diag-to-log-iaclab-prod-cnc` |

| Shared or later | Name |
|---|---|
| Module | `terraform/modules/web` (plan, apps, their settings and diagnostics) |
| GitHub variable group | `vg-iaclab-github` (secret `GITHUB_MIRROR_TOKEN`; never a `SECRET_` name) |
| Pipeline stage | `Publish GitHub Mirror (public snapshot)` |
| GitHub repository | `dw-azure-iac` (same name as the Azure DevOps repository) |
| Decision record | `docs/adr/0013-a-public-edition.md` |
| Control and risks | AC-22 "Publicly accessible content"; R-30 to R-33 |
| Later, with the domain | DNS zone `<your-domain>`, site at `dw.<your-domain>`; Traffic Manager profile `tm-iaclab-public` (optional) |

Web app names are global (`<name>.azurewebsites.net`): pre-flight confirms
each is free. Each app's system-assigned identity takes the app's name.

## 5. Security configuration of each app

| Setting | Value |
|---|---|
| HTTPS only; minimum TLS | On; TLS 1.2 minimum |
| FTP and FTPS; publishing basic authentication | Disabled; both basic-auth publishing methods off |
| Kudu (SCM) site | Access restricted to deny all: deploys never use it |
| Remote debugging; client affinity cookie | Off; off |
| HTTP/2 | On |
| Identity | System-assigned; its data roles granted in tier 0 |
| Outbound | VNet integration, all traffic routed (B1) |
| Runtime | Node.js LTS, pinned |
| Response headers (in the app) | Content-Security-Policy, Strict-Transport-Security, X-Content-Type-Options, Referrer-Policy, frame-ancestors none |

## 6. Diagnostic settings (pre-approved by the owner, 2026-10-17)

Each resource has its own setting, to its environment's Log Analytics
workspace. Production and prod-dr also send to the region's write-once
archive (`stiaclabarchivewus` / `stiaclabarchivecnc`), like every other
production setting since PR 131; dev and test send to the workspace only.

| Resource | Categories | Why |
|---|---|---|
| Each web app | AppServiceHTTPLogs | Every request: who visited what, and the status code |
| | AppServiceConsoleLogs | The app's own output, crashes included |
| | AppServiceAppLogs | The review platform's audit events ("persona X viewed document Y"): the ethical-wall evidence |
| | AppServiceAuditLogs | Publishing sign-ins - expected empty, with FTP and basic authentication off |
| | AppServiceIPSecAuditLogs | Hits on access restrictions, such as the closed Kudu site |
| | AppServicePlatformLogs | Container start, stop and package mount - where a failed canary shows |
| App Service plan | None | It emits metrics only, and metrics are not collected |
| Package storage (blob) | StorageRead, StorageWrite, StorageDelete | Who uploaded each package; when each app fetched it. Low volume |
| Matter storage (blob, stage 07) | StorageRead, StorageWrite, StorageDelete | Every read of a client document is evidence of who saw what |

Not enabled: AppServiceAuthenticationLogs (no App Service authentication
is used), AppServiceAntivirusScanAuditLogs and AppServiceFileAuditLogs
(Windows or Premium tiers only), and all metrics. The first deploy to dev
confirms each category exists on F1 and measures the volume, as with SQL's
categories; a category F1 does not offer is dropped in dev and test only,
as a recorded difference.

## 7. Proving the unknown: the package canary

Whether the app can fetch its package from a storage account that denies
the internet is not documented. Test is on F1 (no VNet integration, D1), so
**production's first deploy proves it**, before anything is public:

1. Production's package account denies by default and admits only
   `subnet-app`.
2. Deploy the site; the pipeline's smoke test checks that the page served
   is the new build (a build ID in a response header).
3. **If it works**, the site can go public. **If not**, the fallback is a
   reviewed exception for the package account only: it admits App
   Service's published outbound addresses, read-only, through the app's
   identity. The package holds public code, so nothing confidential depends
   on it.

## 8. The public site build

`Build-ComplianceSite.ps1 -Edition Public` builds a second copy of the site
from the same commit:

- **Home page:** the README walkthrough; the decision records, runbooks and
  roadmap rendered as pages, with repository links rewritten to site pages
  or to the GitHub mirror.
- **Every compliance document**, as today.
- **Licensed text removed:** CIS, PCI DSS, SOC 2 and ISO/IEC 27017 rows show
  the control ID and a link to the publisher, not the title.
- **No access-token script:** the page is public.
- Footer: "DW Security Services, LLC is a fictional company, not affiliated
  with any real company of a similar name; its platform, controls and
  evidence are real."
- **A public content check fails the build** if the output contains an email
  address (other than placeholders), a public IP address, a shared access
  signature, anything from `compliance/sources/`, or a licensed title from
  the catalogs.

The private evidence site and its write-once snapshots stay exactly as they
are: the audit record.

## 9. The GitHub mirror

- **Owner steps (a runbook will walk through them):** create an empty public
  repository; create a fine-grained token limited to that one repository
  with *Contents: read and write*, expiring in 90 days; store it in the
  Library group `vg-iaclab-github`.
- **After each deploy to main**, a pipeline stage exports the tree of that
  commit **without `compliance/sources/`**, commits it on top of the
  mirror's history as one commit titled after the pull request, authored
  by your GitHub *noreply* address, and pushes.
- **The same public content check** runs on the exported tree first; any
  hit stops the push.
- The README links to the mirror; the mirror's README notes that the
  source of truth and the full history are private.

## 10. The mock review platform (stage 07) - shape only

A detailed design follows when stage 07 starts; this fixes the shape:

- **Personas, no accounts:** a visitor picks "contract reviewer on matter
  A", "reviewer on matter B" or "client attorney". The server enforces what
  each persona may do: the ethical wall between matters, view without
  download, every view logged.
- **Synthetic data only**, generated by code: matters with fake personal,
  health and student records and published test card numbers, so detection
  and redaction can be shown.
- **No uploads from the public.** Visitor changes - coding decisions,
  production requests - are reset every night.
- **Abuse limits:** per-address rate limiting in the app; the fixed-price B1
  plan caps cost (it does not autoscale).
- **Real identity stays where it is proven:** administration through Azure,
  with multi-factor authentication and just-in-time roles.
- **Disaster recovery:** matter storage is read-access geo-redundant, so the
  Canada Central copy serves the demo read-only during a failover; SQL is
  geo-restored as today.

## 11. Expected Azure Policy findings for App Service

Confirmed after the first deploy to dev; each is fixed or exempted with its
four parts (best practice, cost, blocker, revisit).

| Finding | Handling |
|---|---|
| HTTPS only, latest TLS, FTP off, remote debugging off, managed identity, HTTP/2, latest runtime, resource logs, VNet integration | Fixed by configuration (the F1 VNet finding: exempted, dev and test only) |
| Public network access should be disabled | Exempted: public by design (waiver) |
| Private endpoints should be used | Exempted: budget, about $95 a month for the estate (waiver) |
| Client certificates should be required | Exempted: anonymous visitors (waiver) |
| App Service authentication should be enabled | Exempted: needs an app registration, which the tenant forbids; persona design instead (waiver) |
| Microsoft Defender for App Service | Budget gap, priced at the time |

## 12. Governance

- **ADR-0013** "A public edition": what is published, what never is, and why.
- **New control AC-22** (publicly accessible content): only the pipeline
  publishes; every publication passes the public content check; what may
  never be published is listed.
- **New risks:** R-30 abuse of the public demo (traffic, cost, content);
  R-31 information disclosure through the public site; R-32 confusion with a
  real company of a similar name; R-33 licensed material published by
  mistake.
- **Data classification:** a `public` label.
- **What is real and what is simulated:** updated to say the site is public.
- **SC-5** (denial-of-service protection): partial; a web application
  firewall is a budget gap (Azure Front Door, about $35 a month).

## 13. Cost

| Item | Monthly |
|---|---|
| Today's run rate | about $55 |
| prod B1 plan | $13.14 |
| dev and test F1 plans | $0 |
| Package and matter storage, logs | about $2 |
| **Steady state** | **about $70** (to be re-priced: see the status note) |
| During a DR drill | plus $13.14 a month, prorated hourly (a drill costs cents) |
| Later: domain and DNS zone | about $1.50 |

## 14. Pull request sequence

| PR | Scope | Azure changes |
|---|---|---|
| PE-1 | Public build mode, public content check, disclaimer, ADR-0013, AC-22, risks R-30 to R-33 | None |
| PE-2 | GitHub mirror stage (after the owner's repository and token exist) | None |
| PE-3 | `modules/web`, package storage, `subnet-app` delegation; dev, test and prod; prod-dr declared but off | Plans, apps, accounts |
| PE-4 | Tier 0: each app identity's Storage Blob Data Reader on its package container | Role assignments |
| PE-5 | Deploy step and smoke test; the canary in test; then production | App settings |
| PE-6 | Policy exemptions found in dev; diagnostic volume reviewed | Exemptions |
| Stage 07 | The mock review platform (own design) | Matter storage, app |
| Later | Custom domain, certificate, optional Traffic Manager; a web-tier DR drill | DNS |
