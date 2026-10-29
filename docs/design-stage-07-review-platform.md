# Design: stage 07 - the mock review platform

> **Status: approved by the owner (2026-10-17):** the names (section 11),
> the diagnostic settings (section 12) and every recommendation in
> section 17 (D2 to D11). Built by the pull requests in section 16;
> decision record [ADR-0014](adr/0014-matters-as-containers-holds-as-code.md).
>
> **Scope decided by the owner (2026-10-17):** review only (no intake
> verification); productions delivered by expiring link; legal holds and
> destruction certificates in scope; **one storage container per matter**.
> Earlier decisions that still apply: option B from the public-edition
> design (no web app in dev, test on Free F1, production on Basic B1),
> its pre-approved names and diagnostic categories, and Node.js
> (TypeScript) because run-from-package does not support Python.

## 1. Goal

DW Security Services hosts its clients' documents for review. Stage 07
builds the one system of the company that really runs: a **mock review
platform** on the real platform, with synthetic data. It must prove:

1. **The ethical wall:** a reviewer on one matter can never see another
   matter, and every attempt is logged.
2. **Review:** documents viewed in the browser (no download), coded
   (responsive, privileged, confidential), every decision recorded with
   who, what and when.
3. **Productions:** a case manager produces the responsive, non-privileged
   documents with Bates numbers and a privilege log; the receiving party
   gets an **expiring link**.
4. **Legal holds as code:** a hold is placed and released by pull request
   and enforced by Azure (a blob legal hold), not by the app.
5. **Defensible disposition:** a closed matter is deleted by pull request
   behind the owner's manual verification, checked by the pipeline, and
   recorded in a **destruction certificate**.
6. **Every infrastructure aspect, disaster recovery included:** the app
   comes back in Canada Central in a drill, like the database.
7. **An audit, as an auditor would run it:** pick a standard, follow each
   requirement to its control, its documents and its evidence, including
   the platform's own live evidence - without ever seeing a client's
   document.

**Out of scope (owner, 2026-10-17):** intake verification (hash checks
against a collection manifest, SOD-05 stays "Designed"), processing
(text extraction, de-duplication) and anything public (the public edition
stays tabled).

## 2. Pre-flight results that shape the design (2026-10-17)

| Finding | Consequence |
|---|---|
| Run rate without object replication: **about $18 a month** (October 1-17: $35.12, of which $25.11 was the three state accounts) | Room for B1 and a private endpoint (section 15) |
| App Service Linux offers `NODE\|24-lts`, supported until 2028-04-30 | Node.js 24 LTS, pinned |
| **The agent image has no Node.js and no SQL client** | Node.js 24 joins the pinned toolchain; agent image 1.0.2 (tier 0, built on the owner's PC). The database step is a small Node.js script (`tedious`, an access token from `az`), so there is one runtime |
| **The pipeline identities cannot grant roles** (their only `Microsoft.Authorization` permission is locks) | The app's roles are granted in tier 0 (`shared/identity`), so the app needs an identity that exists before it: **user-assigned identities** (section 7) |
| **The pipeline identities can't create or attach user-assigned identities either** (found in PR 07-3's pre-flight, 2026-10-17): their deployer role excludes `Microsoft.ManagedIdentity/userAssignedIdentities/write` and `.../*/action` (attach, token revocation), so the pipeline can neither mint an identity nor borrow one's permissions | **All four identities are created in tier 0** - in its regional roots `shared/cicd-wus` and `shared/cicd-cnc` (PR 07-4), because `shared/identity` reads no region - and their roles are granted in `shared/identity` by object ID (PR 07-4b). The pipeline gets **Managed Identity Operator on those four identities only**, so it can attach them to the apps and the matter accounts and to nothing else: it gains no access it doesn't already have (it is already SQL admin and writes the matter documents) |
| The pipeline identities are members of the SQL admin group | They can create the app's database users. `CREATE USER ... FROM EXTERNAL PROVIDER` run by a service principal needs the server to read Microsoft Graph (Directory Readers, which the tenant won't grant), so the users are created **by SID** (`WITH SID = ..., TYPE = E`), which needs no Graph lookup |
| `subnet-app` (prod 10.5.1.0/24, prod-dr 10.9.1.0/24) is empty: no delegation, only the `Microsoft.Sql` endpoint | Delegated to `Microsoft.Web/serverFarms` in place; `Microsoft.Storage.Global` endpoint added |
| `nsg-app-prod` outbound: data subnet 1433, `Sql.WestUS` 1433 and 11000-11999 (SQL's Redirect policy, added 2026-10-25 after the first app drill), then deny all | The "egress gap" closes with **service-tag rules, no NAT gateway**: the app needs only SQL and Storage (section 8) |
| Agent subnets have `Microsoft.KeyVault`, `Microsoft.Sql`, `Microsoft.Storage.Global` endpoints | Adding `Microsoft.Web` lets the apps' access restrictions admit the agents (deploys and smoke tests) |
| Guardrails G1-G9 apply to every new storage account: no shared keys, firewall Deny with the trusted-services bypass, TLS 1.2, HTTPS, no public blobs; location = resource group's | The matter accounts are built like the evidence accounts |
| **Storage firewall: a shared access signature does not open it** | An expiring link to storage would not work for a receiving party outside Azure. **The link points at the app**, which streams the files with its identity (section 5.4) |
| A container-level legal hold is an ARM action (`setLegalHold` / `clearLegalHold`), not a property | Placed and released by `azapi_resource_action` in Terraform |
| A CanNotDelete lock on a storage account also blocks deleting its containers through Azure Resource Manager | Disposition lifts the matter account's lock in the same PR: that triggers the existing **manual verification gate** - the owner's second approval of a destruction (section 6.4) |
| **Secure by default (owner, 2026-10-17)** | The app holds **no secret at all**: identities for SQL, storage and keys; sessions and link tokens are random values stored hashed. There is nothing to leak, rotate or move |
| Matter data needs **a key per matter**, which the platform keys can't give | **Customer-managed keys in Key Vault, one per matter** (an encryption scope per container): destroying a matter also destroys its key, so every copy - soft-deleted, geo-replicated, backed up - becomes unreadable (**crypto-shredding**, section 7.1) |
| The prod secrets vaults are deleted until 2026-10-24 (step 3 recreates them) | The matter keys go in **their own permanent vaults** in their own resource groups, not in a temporary vault: a key can't be copied out of a vault (only re-wrapped under a new key), the secrets vaults' tier-0 grants assume one vault per resource group (checked 2026-10-11), and keys and secrets are better apart (different roles, different people) |
| A container's default encryption scope is set at creation and can't be changed (Terraform replaces the container); infrastructure encryption is settable only when an account is created | Both are in from the first PR: every matter is encrypted with its own key from its first byte |
| An encryption scope can be disabled but never deleted | Disposition disables the scope and deletes the key |

## 3. Architecture

```
  owner's PC (access restriction: ADMIN_IP_ADDRESS)     receiving party
            |                                                 | (expiring link -
            v                                                 v  public edition)
  +-------------------- West US, production --------------------------------+
  |  asp-iaclab-prod-wus (B1 Linux)                                          |
  |    app-iaclab-review-prod-wus  identity: id-iaclab-review-prod-wus       |
  |      | VNet integration, all traffic routed (subnet-app)                 |
  |      |-- 1433 --> pe-sql-iaclab-prod-wus (subnet-data) --> SQL (alias)   |
  |      '-- 443 ---> stiaclabmatterprodwus (RA-GRS, firewall Deny)          |
  |                     matter-dw-2026-0001, matter-dw-2026-0002, ...        |
  |                     each in its own encryption scope, its own key in:    |
  |                     kv-iaclab-keys-prod-wus (purge protection, 90 days)  |
  +--------------------------------------------------------------------------+
  +-------------------- Canada Central, prod-dr (cold) ---------------------+
  |  asp/app-iaclab-review-prod-cnc, created by dr_mode drill / failover     |
  |    identity: id-iaclab-review-prod-cnc (warm: exists, roles pre-granted) |
  |    reads the matter account's read-only secondary (East US)              |
  |    database: the geo-restored copy, through the SQL alias                |
  +--------------------------------------------------------------------------+
```

- **One App Service plan per environment**, the review app on it. The
  public site joins the same plan when the public edition is built.
- **Inbound is closed until the public edition:** the app admits the
  owner's address (the Library secret `ADMIN_IP_ADDRESS`, never in the
  repository) and the West US agent subnet; everything else gets 403
  (decision D2).
- **Data:** documents in the matter's container; work product (coding,
  productions, audit trail) in the existing SQL database.

## 4. Environments

| Environment | Web tier | Matter storage | Database | Proves |
|---|---|---|---|---|
| dev | **none** (option B) | `stiaclabmatterdevwus` with one canary matter | dev's database | The Terraform paths first: container, legal hold placed and released, disposition. The app's integration tests run **on the agent** against dev's database and storage |
| test | `app-iaclab-review-test-wus` on **F1**, no VNet integration | **none**: synthetic documents bundled in the package | **none**: an in-memory store | The package starts and behaves on the real App Service platform. F1 can't reach West US storage behind a firewall, and admitting App Service's shared outbound addresses in SQL would admit every tenant on them |
| prod | `app-iaclab-review-prod-wus` on **B1** | `stiaclabmatterprodwus`, read-access geo-redundant | prod's database, through the private endpoint | Everything |
| prod-dr | `app-iaclab-review-prod-cnc`, cold | prod's account, read-only secondary | the geo-restored copy | Disaster recovery |

The same package runs everywhere; one setting (`STORE=memory` in test)
switches test to its bundled data. Every Azure-side behavior is proven
in dev or in production's first deploy, which happens while the app is
reachable only from the owner's address.

## 5. The app

Node.js 24 LTS, TypeScript, a small server rendering HTML (no front-end
framework, no client-side bundle). Source in `app/review/`; dependencies
pinned by `package-lock.json` with integrity hashes and installed with
`npm ci`.

### 5.1 Personas, no accounts

The tenant forbids app registrations, so there is no real sign-in. The
first page is a **simulated sign-in ("Sign in as...")**: a card per
persona, under a banner saying the accounts are simulated. **The server**
decides what each persona may do:

| Persona | Sees | May |
|---|---|---|
| Reviewer, matter A | Matter A's documents, except those coded privileged by someone else | View and code |
| Reviewer, matter B | The same, matter B only | The same |
| Client attorney (outside counsel for client X) | **Every document of every matter of client X**, privileged ones included, with all coding and its history; nothing of other clients | Overrule coding, approve a production before it is issued (the client's approval, SOD-06) |
| Case manager (DW hosting staff) | Every matter's coding and production status; documents only when building a production | Build productions, issue and revoke links (SOD-06: reviewers can't produce) |
| Receiving party (opposing counsel) | Only the production behind its link | Download it, until the link expires |
| **Auditor** | **No document content.** The audit workspace (section 5.6) | Read-only |

The persona is held in a server-side session (a random session ID in a
cookie, the session row in SQL), so there is no signing key to keep
secret. Switching persona starts a new session; every audit event names
the persona and the session.

Real identity stays where it is proven: administration through Azure,
with multi-factor authentication and just-in-time roles. The persona
model is recorded as a simulated control (STMT-REAL-SIMULATED): the
enforcement and the logging are real, the people are not.

### 5.2 The ethical wall

- Every request carries the persona; every document request is checked
  against the persona's matters **on the server**, before any storage call.
- A denied attempt returns 404 (not 403: it doesn't confirm the document
  exists) and writes an audit event `wall.denied`.
- An automated test in the pipeline tries every persona against every
  matter's documents and fails the build on any leak.

### 5.3 Review

- Documents render as HTML in the browser (text, and the extracted text
  of PDFs pre-rendered by the generator); **no download button** for
  reviewers; card numbers in "cardholder" matters shown masked.
- Coding: responsive / not responsive, privileged, confidential, hot,
  with a note. Stored in SQL with persona, time and previous value, in an
  **append-only ledger table** (decision D11): SQL itself refuses updates
  and deletes, and its cryptographic digest shows any tampering, by
  anyone, the database administrator included. The audit events of
  section 5.5 go to a ledger table too.

### 5.4 Productions and expiring links

1. The case manager builds a production: the matter's documents coded
   responsive and not privileged. The app stamps Bates numbers
   (`DW000001` onwards per matter), writes the produced files and a
   **privilege log** (CSV) to `productions/<production id>/` in the
   matter's container, and records the SHA-256 of each file.
2. The client's attorney approves that exact production (the SHA-256 of
   its manifest; SOD-06); then the case manager issues a **link** with an
   expiry (decision D7: 7 days by default, 14 at most). **The link carries
   only its ID; the secret is a separate access code** (owner, 2026-10-21):
   a random 256-bit value shown once, stored only as its SHA-256 and
   **never logged** - App Service's request log records every URL, so a
   token in the link would have been. The code is typed into a form; audit
   events carry the link's ID.
3. The receiving party opens the link, enters the code and gets a session
   of at most an hour, in its own cookie; the app streams each file with
   its own identity, checked against its recorded SHA-256. The storage
   firewall stays closed.
4. Expired or revoked links return 410 Gone. Every download is recorded
   (link ID, file, hash, address) in an append-only ledger table and is an
   audit event (`production.downloaded`: link ID, file, hash; the address
   stays in the table).

Built in PR 07-8d2: one Bates number per document (a native production),
card numbers redacted to the last four, privilege log as CSV (owner,
2026-10-21). A later production carries only documents not yet produced.

During a disaster-recovery drill or failover, productions are **off**: the
matter account's secondary copy is read-only (section 10).

### 5.5 Audit events

Written as one JSON line per event to the app's log (category
`AppServiceAppLogs`, section 12): `persona.selected`, `document.viewed`,
`document.coded`, `wall.denied`, `production.built`, `production.viewed`,
`production.approved`, `link.issued`, `link.revoked`, `link.denied` (a
wrong access code), `link.opened`, `production.downloaded`, `link.expired`
(an attempt on an expired or revoked link). With the matter
account's `StorageRead` logs they answer "who saw what" for any matter.

### 5.6 The audit workspace (auditor persona)

An auditor picks a standard and is walked through it as in a real
engagement:

1. **Choose a framework:** SOC 2, ISO 27001, HIPAA, PCI DSS, NIST 800-53,
   FERPA, CIS and the rest of the catalog.
2. **Its matrix:** every requirement, its status and the control that
   meets it - the compliance site's framework page, built from the same
   commit as the app and served inside the app (decision D8).
3. **Each control:** its implementation statement (the system security
   plan), the policies and procedures behind it, its evidence (pipeline
   runs, Log Analytics queries, write-once snapshots) and any open gap or
   risk acceptance.
4. **Live evidence from this platform**, next to the controls it
   supports:

| Evidence | Supports |
|---|---|
| The ethical-wall test result of the build that is running | AC-3, AC-4, SOD-09 |
| Audit events, metadata only (persona, matter, document ID, time): who viewed what, denied attempts | AU-2, AU-12, HIPAA access logging, FERPA disclosure logs |
| Legal holds in Azure next to the register, with the PRs that placed them | SI-12, SOD-07 |
| Productions: Bates ranges, file hashes, links issued, downloaded, expired | SOD-06 |
| Destruction certificates | MP-6, SOD-08 |

**No document content for the auditor:** an audit samples the evidence of
the controls, not the clients' documents (least privilege; a real auditor
would see client data only under the client's agreement). Document IDs
and hashes are shown; opening one returns 404 and an audit event, like
any other persona outside its scope.

The auditor's own activity is logged like everyone's
(`audit.viewed`), so the audit trail of the audit exists too.

Built in PR 07-8e (owner decisions 2026-10-23):

- **The site** is the one Validate builds from the same commit, packaged
  with each build of the app (`/audit/site/`). Each page carries its own
  scripts and styles inline, so each is served with a
  Content-Security-Policy listing the SHA-256 of exactly its own blocks:
  nothing else can run, and the app's policy still never allows
  `'unsafe-inline'`. It is the site as of the running build; the evidence
  accounts' snapshot of every merge stays the audit record.
- **Holds, live:** Get Container Properties on each matter container,
  with the app's identity, over the blob endpoint the app already reaches
  (`subnet-app` sends everything through the VNet and allows only SQL and
  Storage out - Azure Resource Manager is not an option).
  `role-iaclab-review-app` gains that one read action,
  `blobServices/containers/read` (metadata, no content). Prod's smoke test
  fails unless every hold matches the register.
- **The build's tests** (`scripts/test-evidence.ts`, a test reporter):
  every test file's results, packaged as `evidence/tests.json`.
- **Productions** show who built and who approved each manifest, link and
  download counts and file hashes - never an access code's hash, never a
  receiving party's address.

## 6. Matters as code

### 6.1 The matter register

`terraform/environments/prod-matters.json` (read by prod and prod-dr, like
`prod-secrets.json`) and `dev-matters.json` declare each matter, with no
document content. **Entries are never removed** (owner, 2026-10-18): the
status goes `open` -> `closed` -> `disposed`, and a matter under legal
hold can't be disposed (a validation fails the plan). Built by
`terraform/modules/matter-storage`:

```json
{
  "matters": {
    "dw-2026-0001": {
      "status": "open",
      "legal_hold": { "on": true, "tag": "DW20260001", "instruction": "client letter 2026-10-20, approved by general counsel" }
    }
  }
}
```

The descriptive data - client, case, custodians, the documents and their
data elements - is in `app/review/data/matters/<matter id>/matter.json`,
next to the documents themselves.

Terraform makes one container per matter, `matter-<matter id>`
(`matter-dw-2026-0001`), and gives the app the list. The pipeline loads the
synthetic documents generated for each matter into `documents/`
(only files that aren't there yet: never overwriting) - the Matter
Documents stage, `scripts/Sync-MatterDocuments.ps1` (PR 07-6a).

### 6.2 Legal hold

- `legal_hold.on = true` -> `azapi_resource_action` calls `setLegalHold`
  with the hold's tag (3 to 23 letters and digits: the matter ID without
  hyphens). Azure then refuses every change and deletion in the container,
  **for anyone, the owner included**. New files can still be added, so
  productions still work.
- Releasing a hold is a PR setting `on = false` (`clearLegalHold`), on the
  client's written instruction approved by general counsel (SOD-07). The
  instruction is cited in the register and in the PR.
- The nightly drift run compares each container's actual hold with the
  register: a hold missing in Azure, or one the register doesn't have,
  fails the run (*"Legal holds match the register"*, PR 07-6a; tags
  compared without regard to case - Azure stores them in lower case).
  Every deploy also proves each hold: an overwrite Azure must refuse.

### 6.3 Closing a matter

`status = "closed"` stops the app showing it and starts the clock in
STD-RETENTION (30 days to destruction). Nothing is deleted yet.

### 6.4 Disposition

One pull request, which:

1. removes the matter from the register (Terraform deletes the container;
   refused by Azure if a hold is still on: a hold must be released first,
   by its own PR);
2. lifts the matter account's delete lock for that PR, which **pauses the
   dry run and the deploy for the owner's manual verification** - the
   second person's approval of a destruction, as for every lock lift;
3. **crypto-shreds the matter:** disables its encryption scope and deletes
   its key (section 7.1). From that moment no copy of the matter can be
   read, wherever it is;
4. purges the matter's rows from SQL (a migration in the same PR).

Container soft delete keeps the container restorable for 7 days. After
that, the drift run's job **"Closed matters are gone"** confirms the
container is gone (including from soft delete), the scope is disabled,
the key is deleted and no SQL rows remain. The key itself stays
recoverable in the vault's soft delete for 90 days (purge protection: not
even the owner can purge it sooner), then Azure purges it; the job
confirms that too.
The next PR records the **destruction certificate** in
`compliance/documents/disposition-certificates.md` (REG-DISPOSITION):
matter, data classes, hold release (PR and instruction), deletion (PR,
run, time), soft-delete expiry, the key's deletion and purge dates, the
check's runs, and the SHA-256 of the deletion log records (`StorageDelete`
and the vault's `AuditEvent`) exported from Log Analytics. It is issued in
two parts: **data destroyed** (after the 7-day check) and **key purged**
(after 90 days).
Backups expire on their own schedule (STD-RETENTION). A later PR puts the
lock back on.

## 7. Identity and access

| Identity | Created by | Roles (granted in tier 0, `shared/identity`) |
|---|---|---|
| `id-iaclab-review-prod-wus` (user-assigned), production's app | tier 0 (`shared/cicd-wus`), in prod's resource group | `role-iaclab-review-app` (custom: read and create, no delete or move; owner 2026-10-19, instead of Storage Blob Data Contributor) on prod's resource group **with a condition: `matter-*` containers only, creating only under `productions/`**, reads anywhere in them (PR 07-8a); database user (db_datareader, db_datawriter) |
| `id-iaclab-review-prod-cnc` (user-assigned), the DR app | tier 0 (`shared/cicd-cnc`), in prod-dr's resource group (warm: exists all the time, free) | The same, so a failover needs no new grant and no new database user |
| Matter accounts' identities `id-iaclab-matter-<env>-wus` (user-assigned) | tier 0 (`shared/cicd-wus`), in dev's and prod's resource groups | Key Vault Crypto Service Encryption User on the keys resource group (section 7.1) |
| Pipeline identities | (existing) | `role-iaclab-matter-loader` (custom: read and create blobs, no delete, no move; owner 2026-10-18, instead of Storage Blob Data Contributor) on dev's and prod's resource groups, with a condition: `matter-*` containers only, and everything but listing names only under `documents/` (loading the synthetic documents) |

- **Why user-assigned:** a system-assigned identity only exists once the
  app does, and the pipeline can't grant it roles. A user-assigned
  identity is created first, granted in tier 0, then attached by the
  pipeline (Managed Identity Operator on that identity alone).
- **Why one per region:** an identity is a regional resource; the DR app
  must not depend on a West US resource during a West US outage.
- **Database users are made by the pipeline** for both identities in
  prod's database, so the geo-restored copy already contains them. Schema
  changes are migrations run by the pipeline (SQL admin group); the app
  holds read and write on data only, no DDL.
- Delete locks on both identities: recreating one would change its
  object ID and break every grant.

### 7.1 Encryption keys: one per matter

| Piece | Setting |
|---|---|
| Vault | `kv-iaclab-keys-<env>-wus` in its own resource group `rg-iaclab-keys-<env>-wus` (dev, prod). Holds keys only, never secrets. RBAC, firewall Deny (agent subnets, the owner's address, trusted Azure services - Azure Storage reaches it as one), **purge protection on and 90-day retention from creation** |
| Key per matter | `key-matter-<matter id>`: RSA 3072 (decision D10), wrap and unwrap only, **rotated automatically every year** (cryptoperiod in STD-CRYPTO; the compliance initiatives' rotation check set to 365 days, 2026-10-18), expiring after two; the scope follows the newest version |
| Account key | `key-matter-account`: the same settings. Azure requires customer-managed keys at account level before any scope can use one; it protects only what is outside the matter scopes |
| Encryption scope per matter | `matter<matter id without hyphens>` (`matterdw20260001`), the key above, **infrastructure encryption required** (a second, platform-key layer underneath); the container's default scope, with no per-file override |
| Account | `infrastructure_encryption_enabled`; its own user-assigned identity `id-iaclab-matter-<env>-wus`, the one Azure Storage uses to reach the keys |
| Roles (tier 0) | Pipeline identities: Key Vault Crypto Officer on the keys resource groups (create, rotate, delete keys - by PR only). Each matter account's identity: Key Vault Crypto Service Encryption User on its resource group. The owner: Crypto Officer **eligible** through PIM, like the other data roles (SOD-02) |
| Disaster recovery | Key Vault replicates itself to the paired region (East US) and stays readable during a West US outage, which is all the secondary copy of the documents needs (proven in the first drill) |

**Order of operations, enforced by Terraform:** key -> scope -> container,
so no file is ever written under another key. A held matter's key and
scope can't be removed: a precondition fails the plan.

The app never touches a key: Azure Storage encrypts and decrypts with the
account's identity. The app's own identity has no Key Vault role at all.

**Considered and left out:** customer-managed keys for SQL's transparent
data encryption. The database holds coding and audit trails, not
documents, and a geo-restore into Canada Central would then depend on the
key's vault being reachable from there. Recorded as an option, not a gap.

## 8. Network

| Change | Where | Why |
|---|---|---|
| `subnet-app` delegated to `Microsoft.Web/serverFarms` | prod, prod-dr | VNet integration |
| `Microsoft.Storage.Global` service endpoint on `subnet-app` | prod, prod-dr | The matter account's firewall admits the subnet, also cross-region (the DR app reading the secondary) |
| NSG rule `AllowStorageOutbound`: `Storage.WestUS` 443 | `nsg-app-prod` (West US) | The app's only other outbound need |
| NSG rule `AllowStorageSecondaryOutbound`: `Storage.EastUS` 443 | `nsg-app-prod` (Canada Central) | The secondary of a West US account is in East US |
| Private endpoint for prod's SQL (decision D3) | `subnet-data`, prod | The app's database traffic on a private address; public access stays for the pipeline agents and the owner's address |
| `Microsoft.Web` service endpoint | agent subnets (tier 0) | The apps' access restrictions admit the agents |
| App access restrictions | every app | Main site: the owner's address and the agent subnet in the app's region; deployment (SCM) site: the agent subnet only |

**The egress gap is closed without a NAT gateway:** the existing
deny-all stays, and the app reaches only SQL and Storage. Identity tokens
come from App Service's local identity endpoint, not the VNet; this is
confirmed on production's first deploy (fallback: an
`AzureActiveDirectory` 443 rule).

The private endpoint and the SQL alias: the alias resolves through the
server's name, which the private DNS zone answers. Proven on the first
deploy; until then, and as the fallback, the existing service endpoint
path (`allow-subnet-app`) stays in place. Prod-dr keeps the service
endpoint path (a recorded difference: the DR database exists only in a
drill).

## 9. Build and deploy

1. **Build and test the review app** (every run that touches `app/`):
   `npm ci`, type check, unit tests, the ethical-wall test, then
   integration tests against dev's database and matter storage as the
   pipeline identity. Builds the zip with a build ID.
2. **Database users for the app:** idempotent T-SQL (by SID) and the
   pending migrations, per environment.
3. **Load synthetic matter documents:** the generator's output for each
   registered matter, uploaded only where missing.
4. **Deploy the review app:** `az webapp deploy --type zip` with the
   pipeline's identity (Microsoft Entra; publishing basic authentication
   off); `WEBSITE_RUN_FROM_PACKAGE=1` mounts it read-only.
5. **Smoke test the review app** from the agent: health endpoint, the
   build ID header, one document per persona, one denied cross-matter
   request.

Promotion is the usual dev -> test -> prod. The app is in `app/`, so the
Detect stage adds it to the chains it runs.

## 10. Disaster recovery

- **Cold web tier:** prod-dr declares the plan and app, created only when
  `dr_mode` is `drill` or `failover`, like its database.
- **Documents:** the matter account is **read-access geo-redundant**; the
  DR app reads the secondary (East US) through the account's firewall
  (`Microsoft.Storage.Global` endpoint). **To prove in the first drill**;
  fallback for this lab: the synthetic documents regenerate from code in
  minutes. Legal holds are replicated with the data.
- **Work product:** the geo-restored database, as today (RPO: the last
  geo-replicated backup).
- **Drill safety:** `dr_mode = "drill"` sets the app's `DR_MODE=drill`
  (PR 07-9): productions and links off, a banner on every page, nothing
  written to storage.
- **Read-only during a failover:** `DR_MODE=failover` (owner, 2026-10-25):
  review continues; productions are paused, with their own banner, until
  the region is back, or until a customer-initiated storage failover makes
  the secondary writable (hours; a runbook step). The app reads the
  secondary through the account's `-secondary` host (`STORAGE_ACCOUNT`).
- The drill's smoke test now exercises a real request path: page, document
  view, coding written to the restored database.

## 11. Names (for the owner's approval)

Pre-approved on 2026-10-17 (public-edition design), used unchanged:
`asp-iaclab-test-wus` (F1), `asp-iaclab-prod-wus` (B1),
`asp-iaclab-prod-cnc` (B1, cold); `app-iaclab-review-test-wus`,
`app-iaclab-review-prod-wus`, `app-iaclab-review-prod-cnc`;
`stiaclabmatterprodwus`; `terraform/modules/web`; diagnostic settings
`diag-to-log-iaclab-<env>-<region>`.

Planned in stage 05 (roadmap), to confirm: `pe-sql-iaclab-prod-wus`,
`nic-pe-sql-iaclab-prod-wus`, `psc-sql-iaclab-prod-wus`, zone
`privatelink.database.windows.net`, link `link-vnet-iaclab-internal-prod-wus`.

New:

| Item | Name |
|---|---|
| App identities (user-assigned) | `id-iaclab-review-prod-wus`, `id-iaclab-review-prod-cnc` |
| Dev matter storage | `stiaclabmatterdevwus` |
| Matter accounts' identities (user-assigned) | `id-iaclab-matter-dev-wus`, `id-iaclab-matter-prod-wus` |
| Key vaults (keys only) and their resource groups | `kv-iaclab-keys-dev-wus` in `rg-iaclab-keys-dev-wus`; `kv-iaclab-keys-prod-wus` in `rg-iaclab-keys-prod-wus` |
| Key and encryption scope per matter | `key-matter-dw-2026-0001`; `matterdw20260001` |
| The matter account's own key (found 2026-10-18: Azure requires account-level customer-managed keys before a scope can use one), in each environment's keys vault | `key-matter-account` |
| Matter containers; hold tag | `matter-<matter id>`, matter IDs `dw-<year>-<4 digits>`; tag = the ID without hyphens (`DW20260001`) |
| Matter registers | `terraform/environments/prod-matters.json`, `dev-matters.json` |
| App source | `app/review/` |
| NSG rules | `AllowStorageOutbound`, `AllowStorageSecondaryOutbound` |
| Pipeline steps | "Build and test the review app", "Database users for the app", "Load synthetic matter documents", "Deploy the review app", "Smoke test the review app" |
| Drift jobs | "Closed matters are gone", "Legal holds match the register" |
| Register | `compliance/documents/disposition-certificates.md` (REG-DISPOSITION) |
| Decision record | `docs/adr/0014-matters-as-containers-holds-as-code.md` (the public edition's ADR moves to 0015) |
| Risks | R-34 a production link forwarded or leaked; R-35 a matter key lost or deleted by mistake. Cross-matter exposure and a failed legal hold are already R-01 and R-03, updated with this design (R-30 to R-33 stay reserved for the public edition) |
| Toolchain | `NODE_VERSION` (24 LTS) and its SHA-256 in `versions.env`; agent image 1.0.2 |

## 12. Diagnostic settings (for the owner's approval)

Each resource on its own setting, to its environment's workspace;
production and prod-dr also to the region's write-once archive.

| Resource | Categories | Why |
|---|---|---|
| Each review app (test, prod, prod-dr) | AppServiceHTTPLogs, AppServiceConsoleLogs, AppServiceAppLogs, AppServiceAuditLogs, AppServiceIPSecAuditLogs, AppServicePlatformLogs | Pre-approved: requests, the app's audit events (section 5.5), publishing sign-ins, access-restriction hits, container start and package mount |
| Matter storage, blob service (dev, prod) | StorageRead, StorageWrite, StorageDelete | Pre-approved for prod; the same for dev's canary. Every read of a client document, and the deletion records the destruction certificate hashes |
| Matter storage account (account level) | None | It emits metrics only |
| Each keys vault (dev, prod) | AuditEvent, AzurePolicyEvaluationDetails | As every vault (all categories, owner 2026-10-14): every key operation - create, rotate, wrap and unwrap by Azure Storage, delete - with who and from where. The key-deletion records go into the destruction certificate |
| App Service plans | None | Metrics only |
| Each workspace's transformation rule (`dcr-iaclab-workspace-<env>-<region>`, PR 07-8d1) | LogErrors | Owner 2026-10-21: a failed transformation drops the row, so its errors must be visible. The rule stores App Service request logs without cookie values (session IDs are secrets, risk R-36) |
| Identities, encryption scopes, keys, private endpoint, its network interface, private DNS zone and link | None | None of them has a log category (key operations are in the vault's AuditEvent) |

## 13. Expected policy and Checkov findings

| Finding | Handling |
|---|---|
| HTTPS only, TLS 1.2, FTP off, remote debugging off, managed identity, HTTP/2, latest runtime, resource logs | Fixed by configuration |
| VNet integration (test, F1) | Exempted for test: F1 has none (recorded difference) |
| Public network access should be disabled | Exempted: closed by access restrictions now; public by design later (the public edition) |
| App Service private endpoints | Exempted: inbound is restricted to two sources; a private endpoint per app (about $7.30 each) adds no reachable benefit here |
| Client certificates; App Service authentication | Exempted: personas; no app registrations in the tenant |
| Defender for App Service and Storage | Budget gap, priced at the time |
| **Deny guardrails for App Service** (queued, owner 2026-10-17) | Added in the last PR, once every app passes them |

## 14. Governance

- **ADR-0014** "Matters as containers, holds as code": per-matter
  containers, Azure-enforced holds, disposition by PR, user-assigned
  identities.
- **Controls** move to Implemented only with evidence from a deploy:
  AC-3 / AC-4 (ethical wall and its test), AU-2 / AU-9 / AU-12 (audit
  events, ledger tables), SI-12 (legal hold), MP-6 (disposition, crypto-
  shredding and certificate; AC-4 and MP-6 join the catalog in the PR
  that builds them), SC-7 (egress, access restrictions), SC-8,
  SC-12 / SC-13 / SC-28 (a customer-managed key per matter, yearly
  rotation, double encryption at rest), CP-9 / CP-10 (the drill).
- **Segregation of duties:** SOD-06, SOD-07, SOD-08 and SOD-09 become
  "Built" where the mechanism is real (gates, holds, wall test); the
  people behind them stay fictional (STMT-REAL-SIMULATED).
- **Documents updated:** STD-RETENTION (the mechanisms), the data flow
  (step 9 built), PLAN-BCDR (the app in a failover), the system
  description, the processing register.

## 15. Cost

| Item | Monthly |
|---|---|
| Run rate today (without object replication) | about $18 |
| Production B1 plan | $13.14 |
| SQL private endpoint and DNS zone (D3) | about $7.80 |
| Matter storage (prod read-access geo-redundant, dev geo-redundant), logs | about $1 |
| **Encryption scopes** (found 2026-10-18): $1.95 a month each on read-access geo-redundant storage, $1.30 on geo-redundant, at least 30 days each; disabling a scope at disposition stops it | about $11.70 (6 prod matters) + $1.30 (dev canary) |
| Keys vaults and matter keys (software-protected, D10): operations at $0.03 per 10,000, $1 per automatic rotation (once a year per key) | under $0.50 |
| Test F1 | $0 |
| **Steady state** | **about $53** |
| A DR drill | the B1 plan prorated by the hour: cents |

## 16. Pull request sequence

| PR | Scope | Azure changes |
|---|---|---|
| 07-1 | This design, ADR-0014, risks R-34 and R-35, R-01 and R-03 updated | None |
| 07-2 | Tier 0: Node.js in the toolchain, agent image 1.0.2; `Microsoft.Web` endpoint on the agent subnets | Image, subnets (owner's PC) |
| 07-3 | Both keys vaults and their resource groups (`terraform/modules/matter-keys`), with their locks | Vaults |
| 07-4 | Tier 0, regional roots `shared/cicd-wus` / `-cnc`: the four user-assigned identities with their locks | Identities (owner's PC) |
| 07-4b | Tier 0, `shared/identity`: the key roles of section 7.1 (pipeline Crypto Officer, matter identities' Crypto Service Encryption User, the owner's eligible Crypto Officer); the pipeline's Managed Identity Operator on the four identities only, and an access check that it holds it nowhere else (its "and on all four" half follows in the next PR: the checks run before tier 0 applies) | Role assignments (owner's PC) |
| 07-5 | Dev: `stiaclabmatterdevwus`, `dev-matters.json` with a canary matter - key, scope, container, hold placed | Dev keys and storage |
| 07-6a | Dev: the canary's documents loaded (Matter Documents stage), Azure refusing an overwrite under the hold on every deploy, the nightly "Legal holds match the register" job, the register guard (no entry removed, no status backwards); a register-only change now runs the West US chain. Needs tier 0's `role-iaclab-matter-loader` (PR 151) | Dev storage (data only) |
| 07-6b | Dev: the canary's hold released (a one-line register change) | Dev storage |
| 07-6c | Dev: canary matter disposed and crypto-shredded (the full path, lock lift and both manual verifications included), the nightly "Closed matters are gone" job; VerifyLockRemoval also recognises a matter account's `delete_lock` | Dev storage |
| 07-6d | Dev: the matter account's lock back on | Dev storage |
| 07-7a | Prod and prod-dr: subnet delegation and `Microsoft.Storage.Global` endpoint, the storage NSG rules, the matter-key provider settings; prod: the SQL private endpoint, zone and link. Split from 07-7b (owner, 2026-10-19): Azure Storage refuses a firewall rule for a subnet without its storage endpoint, and prod-dr's endpoint comes from another root | Prod network |
| 07-7b | Prod: `stiaclabmatterprodwus` with the six matters, all under legal hold (owner, 2026-10-19: option A - every matter is active litigation), `prod-matters.json`, the Matter Documents (prod) stage | Prod storage |
| 07-8a | Tier 0: the review apps' storage role `role-iaclab-review-app` (read; create only under `productions/`) | Role assignments (owner's PC) |
| 07-8b | `modules/web`, the **test** app (F1, bundled data, in-memory store), the app's core (personas, the ethical wall and its test, read-only review, card masking, audit events), the build/deploy/smoke steps. Owner 2026-10-19: minimal dependencies (no runtime package; `typescript`, `@types/node` for the type check), Node 24 running the TypeScript directly | Test app |
| 07-8c1 | The app's Azure store (sessions in SQL; coding and audit events in append-only ledger tables; documents from the matter account, checked against their SHA-256), coding and the privileged rule, the SQL migrations and "Database users for the app" step (dev), dev test matter `dw-2026-9002`, integration tests against dev on deploys. Owner 2026-10-20: `tedious` 20.3.8 (removes an advisory in 20.3.5), the split, prod deploys always behind approval | Dev database and storage |
| 07-8c2 | The **prod** app (B1, VNet integration, its identity), the app's database users by SID (both regions' identities), prod migrations, the prod deploy behind the `production` approval, prod smoke test | Prod app, database |
| 07-8d1 | Prerequisites (owner 2026-10-21, after the pre-flight found session IDs in App Service's request logs): each workspace's transformation rule (cookie names only, risk R-36), the pipeline identities' `role-iaclab-review-app` on dev's resource group (an added assignment, so the integration tests write a real production with the app's exact rights), the custom-role exemption's text (six roles) | Workspaces, role assignments |
| 07-8d2 | Productions, Bates numbers (one per document, native files), privilege log, expiring links with a separate access code (the link carries only its ID: App Service logs every URL); migration 002 (six append-only ledger tables); the smoke test ends its sessions, and on test runs a whole production | App, dev and prod databases |
| 07-8e | The audit workspace: the compliance site of the same commit inside the app (served under a hash-based Content-Security-Policy), and live evidence - the build's test results (ethical wall), audit events, legal holds read from Azure next to the register, productions with their approvals, destruction certificates; tier 0 adds `containers/read` to `role-iaclab-review-app` (owner, 2026-10-23); prod's smoke test checks every hold | App, tier 0 |
| 07-9 | Prod-dr cold web tier, drill safety; then a drill by PR | DR |
| 07-10 | App Service deny guardrails, exemptions, the dev canary's destruction certificate, control statuses with evidence | Policy |

## 17. Open decisions for the owner

| | Decision | Owner's decision (2026-10-17): the recommendation |
|---|---|---|
| D2 | Inbound before the public edition | **Owner's address and the agent subnet only** (the app is private until the public edition is built). **Superseded for prod and prod-dr by showcase S-5 (2026-10-29, ADR-0015):** open to anyone; test and every deployment (SCM) site unchanged |
| D3 | Private endpoint for prod's SQL now | **Yes** (about $7.80 a month): the roadmap's stage 07 commitment and the Microsoft cloud security benchmark's network control; the service endpoint stays as the fallback |
| D4 | Node.js on the agent image (tier 0 rebuild on the PC) | **Yes**: the only runtime the build and the database step need |
| D5 | Test without SQL or storage (bundled data, in-memory store) | **Yes**: F1 can't reach either safely; dev's integration tests cover those paths |
| D6 | DR documents from the read-only secondary | **Yes**, proven in the first drill; regeneration from code as the fallback |
| D7 | Production link lifetime | **7 days by default, 14 at most** |
| D8 | Where the auditor reads the compliance documents | **Inside the app**: the compliance site built from the same commit, in the package. The app is private (D2), so the licensed text the site holds stays private; the evidence accounts' own site, admitting auditors by address, stays unchanged as the audit record |
| D9 | Where the matter keys live (owner: "secure by default; a temporary vault if needed") | **Permanent keys-only vaults now**, one per environment in its own resource group - not a temporary vault: keys can't be moved between vaults, only re-wrapped, and keys belong apart from secrets anyway. Nothing moves when the secrets vaults return on 2026-10-24 |
| D10 | Key protection | **Software-protected RSA 3072** (Standard vault). HSM-protected keys (Premium, FIPS 140 Level 3) cost about $5 a key a month at 3072 bits; worth it when a client contract or PCI scope demands it - a key-type change at the next rotation |
| D11 | Coding history and audit events in SQL ledger tables | **Yes**: free on Basic, tamper-evident even against the database administrator |
