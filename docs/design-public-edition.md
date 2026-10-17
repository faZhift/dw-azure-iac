# Design: the public edition

> **Status: TABLED by the owner (2026-10-16)** until the platform is complete and ready to show employers - the budget goes to closing gaps and stage 07 first. Draft; nothing here is built until the
> design is approved. **Pre-approved by the owner (2026-10-17):** decision D1 as revised to option B
> (no web app in dev, test on Free F1, only production on Basic B1), the names in section 4 and the
> diagnostic categories in section 6. Domain: **none at launch** (owner, 2026-10-17) - the default
> `*.azurewebsites.net` addresses (section 4); the owner will buy a domain later.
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
| **Run-from-package is not supported for Python apps** | Write the apps in **Node.js (TypeScript)**: each deploy is a read-only package mounted as the app's files |
| **One Free Linux plan per region per subscription** (error `FreeLinuxAtRegionalCapacityForSubscription`; Microsoft Q&A, 2024) | Dev and test can't both have F1 in West US: **no web app in dev** (option B) |
| **Storage IP rules have no effect for clients in the same region** (Microsoft Learn, storage firewall limitations) | An F1 app (no VNet integration) can't reach any West US storage account behind guardrail G5's Deny firewall: packages are deployed into the app itself (section 7), and test has no matter storage |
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
- **Deploys are packages, not file copies:** the pipeline builds each app
  and pushes the zip into the app itself (`WEBSITE_RUN_FROM_PACKAGE=1`),
  which mounts it read-only. Same method in every environment; no package
  storage account. **No publishing passwords, no FTP**; the Kudu deployment
  endpoint accepts only Microsoft Entra sign-in, from the agent subnets
  only (section 7).
- **Network:** each app's outbound traffic goes through `subnet-app` (VNet
  integration, all traffic routed), so SQL and storage keep denying
  everything but named subnets. Inbound is public by design.
- **Cold standby:** prod-dr declares the same web tier, created only when
  `dr_mode` is `drill` or `failover`, exactly like its database. A drill
  measures how long the public site takes to come back.

### Environments

| Environment | Plan | Why |
|---|---|---|
| dev | **No web app** | The pipeline builds the package and runs its tests on the agent |
| test | **Free F1**, $0 | Pre-production checks of the build and the pages; not a load test |
| prod | **Basic B1**, $13.14 | Production |
| prod-dr | Basic B1, created only in a drill or failover | Cold standby |

**Decision D1 (owner, 2026-10-17), revised the same day to option B after
the pre-flight (section 2): no web app in dev, test on F1, only production
on B1.** What follows from it:

- Only one Free Linux plan fits in West US, so it goes to test; dev has no
  web tier.
- Test has no VNet integration and can't reach West US storage (section 2),
  so **test has no matter storage**: the review platform serves synthetic
  data bundled in its package. Test's SQL firewall admits App Service's
  published outbound addresses instead of `subnet-app` (SQL's firewall,
  unlike storage's, applies to same-region clients) - to be proven on the
  first test deploy. A reviewed difference from production; the
  VNet-integration policy finding is exempted for test.
- **Production is the first environment with the network path and matter
  storage.** Its first deploy is made before anything is public, so a
  failure reaches no visitor.
- F1's limits (60 CPU minutes a day, 1 GB memory, no Always On) are
  acceptable for pre-production checks.

## 4. Names (pre-approved by the owner, 2026-10-17)

| Resource | dev | test | prod | prod-dr (cold) |
|---|---|---|---|---|
| App Service plan | none | `asp-iaclab-test-wus` (F1) | `asp-iaclab-prod-wus` (B1) | `asp-iaclab-prod-cnc` (B1) |
| Public site app | none | `app-iaclab-site-test-wus` | `app-iaclab-site-prod-wus` | `app-iaclab-site-prod-cnc` |
| Mock review platform app | none | `app-iaclab-review-test-wus` | `app-iaclab-review-prod-wus` | `app-iaclab-review-prod-cnc` |
| Matter storage (stage 07) | none | none (bundled synthetic data) | `stiaclabmatterprodwus` | none (reads prod's geo-redundant copy) |
| Diagnostic settings | - | `diag-to-log-iaclab-test-wus` | `diag-to-log-iaclab-prod-wus` | `diag-to-log-iaclab-prod-cnc` |

Dropped with option B: the dev plan and apps, every `stiaclabpkg*` package
account and its `packages` container, and dev's and test's matter storage.

| Shared or later | Name |
|---|---|
| Module | `terraform/modules/web` (plan, apps, their settings and diagnostics) |
| GitHub variable group | `vg-iaclab-github` (secret `GITHUB_MIRROR_TOKEN`; never a `SECRET_` name) |
| Pipeline stage | `Publish GitHub Mirror (public snapshot)` |
| GitHub repository | `dw-azure-iac` (same name as the Azure DevOps repository) |
| Decision record | `docs/adr/0015-a-public-edition.md` |
| Control and risks | AC-22 "Publicly accessible content"; R-30 to R-33 |
| Later, when the owner buys a domain | DNS zone `<your-domain>`, site at `dw.<your-domain>`; Traffic Manager profile `tm-iaclab-public` |

**Public addresses (owner's decision, 2026-10-17): no custom domain at launch; the owner will buy one later.** The
site is `https://app-iaclab-site-prod-wus.azurewebsites.net` and the demo
`https://app-iaclab-review-prod-wus.azurewebsites.net`, with HTTPS from
Microsoft's own certificate. During a failover they are the `-prod-cnc`
addresses; every public page and the README list both. A domain can be
added later without rebuilding anything.

Web app names are global (`<name>.azurewebsites.net`); all were free at the
pre-flight (2026-10-17). Each app's system-assigned identity takes the
app's name.

## 5. Security configuration of each app

| Setting | Value |
|---|---|
| HTTPS only; minimum TLS | On; TLS 1.2 minimum |
| FTP and FTPS; publishing basic authentication | Disabled; both basic-auth publishing methods off |
| Kudu (SCM) deployment endpoint | Microsoft Entra sign-in only (basic authentication off); access restricted to the pipeline agents' subnets |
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
production setting since PR 131; test sends to the workspace only.

| Resource | Categories | Why |
|---|---|---|
| Each web app | AppServiceHTTPLogs | Every request: who visited what, and the status code |
| | AppServiceConsoleLogs | The app's own output, crashes included |
| | AppServiceAppLogs | The review platform's audit events ("persona X viewed document Y"): the ethical-wall evidence |
| | AppServiceAuditLogs | Publishing sign-ins - expected empty, with FTP and basic authentication off |
| | AppServiceIPSecAuditLogs | Hits on access restrictions, such as the closed Kudu site |
| | AppServicePlatformLogs | Container start, stop and package mount - where a failed deploy shows |
| App Service plan | None | It emits metrics only, and metrics are not collected |
| Matter storage (blob, stage 07) | StorageRead, StorageWrite, StorageDelete | Every read of a client document is evidence of who saw what |

Not enabled: AppServiceAuthenticationLogs (no App Service authentication
is used), AppServiceAntivirusScanAuditLogs and AppServiceFileAuditLogs
(Windows or Premium tiers only), and all metrics. The first deploy to test
confirms each category exists on F1 and measures the volume, as with SQL's
categories; a category F1 does not offer is dropped in test only, as a
recorded difference.

## 7. The deploy path

Option B (section 3) puts test on F1, which can't reach West US storage, so
packages don't go through storage at all - in any environment, so test and
production deploy the same way:

1. The pipeline builds the zip on the agent and runs the app's tests there
   (this is what dev was for).
2. It pushes the zip with `az webapp deploy`, signed in with the pipeline's
   identity (Microsoft Entra; basic authentication stays off).
   `WEBSITE_RUN_FROM_PACKAGE=1` makes App Service mount it read-only.
3. The Kudu endpoint admits only the agent subnets: they gain a
   `Microsoft.Web` service endpoint (a tier-0 change, PE-4).
4. The smoke test checks that the page served is the new build (a build ID
   in a response header).

This removes the undocumented step the first draft had to prove with a
canary (an app fetching its package through a Deny storage firewall).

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

- **ADR-0015** "A public edition": what is published, what never is, and why.
- **New control AC-22** (publicly accessible content): only the pipeline
  publishes; every publication passes the public content check; what may
  never be published is listed.
- **New risks:** R-30 abuse of the public demo (traffic, cost, content);
  R-31 information disclosure through the public site; R-32 confusion with a
  real company of a similar name; R-33 licensed material published by
  mistake.
- **Deny guardrails for App Service (queued by the owner, 2026-10-17):**
  HTTPS only, minimum TLS 1.2, FTP off, remote debugging off - added to
  `pa-iaclab-deny-guardrails` in PE-3, once the apps pass them in test.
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
| Matter storage, logs | about $2 |
| **Steady state** | **about $70** (to be re-priced: see the status note) |
| During a DR drill | plus $13.14 a month, prorated hourly (a drill costs cents) |
| Custom domain (if any) | about $1.50, plus the domain itself |

## 14. Pull request sequence

| PR | Scope | Azure changes |
|---|---|---|
| PE-1 | Public build mode, public content check, disclaimer, ADR-0015, AC-22, risks R-30 to R-33 | None |
| PE-2 | GitHub mirror stage (after the owner's repository and token exist) | None |
| PE-3 | `modules/web`, `subnet-app` delegation; test and prod; prod-dr declared but off | Plans, apps |
| PE-4 | Tier 0: `Microsoft.Web` service endpoint on the agent subnets; the pipeline's deploy rights on the apps | Subnets, role assignments |
| PE-5 | Deploy step and smoke test; test, then production | Deploys |
| PE-6 | Policy exemptions found in test; diagnostic volume reviewed | Exemptions |
| Stage 07 | The mock review platform (own design) | Matter storage, app |
| Later | A web-tier DR drill; the custom domain once bought (hostname binding, free managed certificate, DNS zone, optional Traffic Manager) | DNS, bindings |
