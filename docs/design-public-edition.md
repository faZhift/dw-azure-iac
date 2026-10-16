# Design: the public edition

> **Status: TABLED by the owner (2026-10-16)** until the platform is complete and ready to show employers - the budget goes to closing gaps and stage 07 first. Draft, never approved. Nothing here is
> built until it is approved; names are proposals.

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
| dev | **Free F1**, $0 | Fast feedback. F1 has no VNet integration, so dev's data services admit the app's published outbound addresses instead - a reviewed, dev-only difference |
| test | **Basic B1**, $13.14 | Pre-production must match production, including VNet integration and the package canary |
| prod | **Basic B1**, $13.14 | Production |
| prod-dr | Basic B1, created only in a drill or failover | Cold standby |

**Owner decision needed (D1):** test on B1 as above (recommended), or test
on F1 to save $13.14 a month - at the price of first proving the
VNet-integrated path in production.

## 4. Proposed names

| Resource | Name (prod shown; dev/test/DR follow the pattern) |
|---|---|
| Module | `terraform/modules/web` (plan, apps, their settings and diagnostics) |
| App Service plan | `asp-iaclab-prod-wus` (prod-dr: `asp-iaclab-prod-cnc`) |
| Public site app | `app-iaclab-site-prod-wus` |
| Mock review platform app | `app-iaclab-review-prod-wus` |
| Package storage account | `stiaclabpkgprodwus` (container `packages`) |
| Matter storage account (stage 07) | `stiaclabmatterprodwus` (one container per matter) |
| Diagnostic settings | `diag-to-log-iaclab-prod-wus`, as today |
| GitHub variable group | `vg-iaclab-github` (secret `GITHUB_MIRROR_TOKEN`; never a `SECRET_` name) |
| Pipeline stage | `Publish GitHub Mirror (public snapshot)` |
| Decision record | `docs/adr/0013-a-public-edition.md` |
| Later, with the domain | DNS zone `<your-domain>`; Traffic Manager profile `tm-iaclab-public` (optional) |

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

## 6. Diagnostic settings (for the owner's approval)

| Resource | Categories |
|---|---|
| Each web app | AppServiceHTTPLogs, AppServiceConsoleLogs, AppServiceAppLogs, AppServiceAuditLogs, AppServiceIPSecAuditLogs, AppServicePlatformLogs |
| App Service plan | None: it emits metrics only |
| Package storage (blob) | StorageRead, StorageWrite, StorageDelete |
| Matter storage (blob, stage 07) | StorageRead, StorageWrite, StorageDelete - every read of a client document is evidence of who saw what |

Not enabled: AppServiceAuthenticationLogs (no App Service authentication
is used), AppServiceAntivirusScanAuditLogs and AppServiceFileAuditLogs
(Windows or Premium tiers only). Dev measures the volume first, as with
SQL's categories.

## 7. Proving the unknown: the package canary

Whether the app can fetch its package from a storage account that denies
the internet is not documented. Test proves it before production depends on
it:

1. Test's package account denies by default and admits only `subnet-app`.
2. Deploy the site; the pipeline's smoke test checks that the page served
   is the new build (a build ID in a response header).
3. **If it works**, production follows. **If not**, the fallback is a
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
| HTTPS only, latest TLS, FTP off, remote debugging off, managed identity, HTTP/2, latest runtime, resource logs, VNet integration | Fixed by configuration (dev's F1 VNet finding: exempted, dev only) |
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
| test and prod B1 plans | $26.28 |
| dev F1 plan | $0 |
| Package and matter storage, logs | about $2 |
| **Steady state** | **about $83** |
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
