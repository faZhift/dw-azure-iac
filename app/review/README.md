# app/review - the DW review platform

The mock eDiscovery review app (stage 07,
[design](../../docs/design-stage-07-review-platform.md) section 5).
Synthetic data only, simulated accounts.

Node.js 24 runs the TypeScript directly (type stripping): there is no
build output. No web framework. One runtime package: `tedious`, Microsoft's
SQL Server driver (there is no REST interface to Azure SQL data); Storage
is reached through its REST interface with the identity's token. Plus
`typescript` and `@types/node` for the type check. Every package is pinned
with its integrity hash in `package-lock.json` and installed with
`npm ci --ignore-scripts`; the build runs `npm audit` on the runtime ones.

**Override (owner, 2026-10-24):** `package.json` forces `@azure/msal-node`
to **7.1.0**, the fix for GHSA-xcx6-jx8p-x3h5 (high; the nightly's audit
failed on it, #20261024.1). It arrives through `tedious` ->
`@azure/identity` 4.14.0, whose declared range (`^6.0.0`) does not yet
allow the fix. The app never runs MSAL - SQL signs in with a token the app
already holds (`azure-active-directory-access-token`) - and the tests, the
integration tests' real SQL sign-ins and every smoke test prove the
override harmless. **Remove it** once an `@azure/identity` release accepts
`msal-node` 7.1.0 or later.

| Path | What |
|---|---|
| `src/server.ts` | The HTTP server: routes, security headers, the cross-site request check |
| `src/wall.ts` | **The ethical wall**: what each persona may see, decided before anything is read |
| `src/personas.ts` | The simulated sign-in's personas, built from the matters |
| `src/sessions.ts` | Server-side sessions (only a random ID in the cookie) |
| `src/audit.ts` | Audit events: one JSON line each, to Log Analytics |
| `src/mask.ts` | Card numbers masked to their last four digits |
| `src/data.ts` | The matters' metadata and SHA-256s (the synthetic files bundled in the package) |
| `src/store.ts` | What changes - sessions, coding, the audit ledger - and where document text comes from; the in-memory store |
| `src/azure.ts` | Production's store: SQL (sessions; coding and audit events in append-only ledger tables), document text from the matter account, checked against its SHA-256 |
| `src/productions.ts` | **Productions** (PR 07-8d2): what is produced, withheld and left out; Bates numbers; the stamped files, privilege log and manifest; link access codes |
| `src/production-routes.ts`, `src/production-pages.ts` | Their routes and pages: build (case manager), approve (the client's attorney, SOD-06), issue and revoke links, and the receiving party's access code and downloads |
| `src/audit-workspace.ts`, `src/site.ts` | **The audit workspace** (PR 07-8e): the auditor's view - the compliance site of the same commit, served under a hash-based Content-Security-Policy, and live evidence |
| `src/tokens.ts` | Microsoft Entra tokens: App Service's managed identity, or `az` on a pipeline agent - never a password or key |
| `db/migrations/*.sql` | The database's tables, applied by `scripts/Update-ReviewDatabase.ps1` (each recorded with its SHA-256; applied ones are never changed) |
| `test/integration.test.ts` | The Azure store against dev (test matter `dw-2026-9002`), run by the pipeline after each deploy; skipped elsewhere |
| `test/wall.test.ts` | **The ethical-wall test**: every persona against every document of every matter, with expectations built independently from the raw data |
| `test/server.test.ts` | The same over real HTTP, plus sign-in, headers, masking and the audit log |
| `test/productions.test.ts`, `test/production-flow.test.ts` | Productions without HTTP, then end to end over HTTP: who may do each step, 410 for revoked and expired links, no secret in the audit log |
| `test/audit-workspace.test.ts` | Only the auditor gets in; each site page's policy lists exactly its own scripts; holds against the register; no content, no access code, no address |
| `scripts/test-evidence.ts` | A test reporter: the build's results by file, packaged as `evidence/tests.json` for the auditor |
| `scripts/smoke.ts` | The pipeline's smoke test of a deployed app; with `--productions` a whole production too (run on test until test was destroyed, wind-down W-4). It ends every session it opens |

## Run it locally

```bash
npm ci --ignore-scripts
npm run typecheck
npm test
npm start
```

Then open http://localhost:8080 and pick a persona.

## Stores

`STORE=memory` (test until W-4, local runs, and prod since wind-down W-3,
2026-10-30): the bundled synthetic matters, in-memory sessions and coding.

`STORE=azure` (production until W-3, PR 07-8c2; database users by SID with per-table
grants, created by `scripts/Update-ReviewDatabase.ps1 -AppUsers`): `SQL_SERVER`, `SQL_DATABASE`,
`STORAGE_ACCOUNT` and `TOKEN_SOURCE` (`app-service`, with `AZURE_CLIENT_ID`
naming the user-assigned identity; or `azure-cli`). Coding, audit events
and productions go to **append-only ledger tables**: SQL refuses any update
or delete, for everyone, and a change of mind is a new row (a revoked link
is a revocation row; a download count is a count of rows).

## Productions (PR 07-8d2)

1. The **case manager** builds a production of a matter: every document
   whose latest coding is responsive and not privileged, and not already in
   an earlier production. Each gets a Bates number (`DW000001` onwards per
   matter) and becomes `productions/<production id>/DW000001.txt` in the
   matter's container: the reviewed text with card numbers masked to their
   last four digits, and the number - plus "CONFIDENTIAL - SUBJECT TO
   PROTECTIVE ORDER" when coded confidential - at its foot. With it:
   `privilege-log.csv` (cumulative; every cell quoted, formulas defused) and
   `manifest.sha256` (`sha256sum -c` checks the files). Files are
   create-only: nothing is ever replaced.
2. The **client's attorney** approves that exact production: its manifest's
   SHA-256 (SOD-06). Before that, no link can be issued.
3. The case manager issues a **link** (1 to 14 days, 7 by default). The link
   carries only its ID; the **access code** - 256 random bits - is shown
   once and stored only as its SHA-256. It never goes in a URL: App
   Service's request log records every path (PR 07-8d1).
4. The **receiving party** opens the link, types the code (a form post) and
   gets a session of at most an hour, in its own cookie sent only to
   `/receive/`. Every download is checked against its recorded SHA-256 and
   recorded with the address it went to. A revoked or expired link answers
   410 Gone.

`DR_MODE` (PR 07-9) is prod-dr's `dr_mode`: `drill` or `failover` turns
productions and links off (503) and puts a banner on every page. A drill
writes nothing to storage; in a failover the documents are the
read-only secondary (`STORAGE_ACCOUNT=stiaclabmatterprodwus-secondary`),
so productions wait until West US returns. Unset means `off`.

## The showcase (S-3a, ADR-0015)

`SHOWCASE=on` (prod and prod-dr; unset means `off`) makes the app ready to
be public. Since S-5 (2026-10-29) prod is open to anyone (the web module's
`public_access`); test stays private, and closing the door is one line
(`docs/operations.md`).

- **Every session is a sandbox** (`src/sandbox.ts`), the owner's included
  (owner, 2026-10-26). Reads are real: documents, holds, the ledger's
  coding and productions, audit events. Writes stay in that session's
  memory, shown to it alone and gone at sign-out, expiry or a restart:
  coding, productions and their files, approvals, links, revocations and
  downloads. A request without a session gets a throwaway sandbox. Sessions
  and audit events stay real; a sandbox's writes are logged with
  `detail: sandbox`, never with a note's text.
- **Memory is bounded:** 2 MB a sandbox (then 429 "This sandbox is full"),
  48 MB and 500 sandboxes in all, least recently used evicted first; the
  pool keys sandboxes by the SHA-256 of the session ID. (The B1 plan peaked
  at 76% memory, mostly the platform; the app itself at 41 MB.)
- **Rate limits** (`src/ratelimit.ts`): 120 requests and 40 POSTs a minute
  per client address (the last `X-Forwarded-For` entry, which App Service's
  front end appends), then 429 with `Retry-After`; `/health` is exempt.
  Prod's busiest minute in 7 days was the pipeline's smoke test: 45
  requests, 22 POSTs. Agents can't be exempted by address - they reach the
  app from public addresses too. Addresses are kept hashed, in memory, at
  most 10,000.
- **`X-Robots-Tag: noindex, nofollow`** on every response and a
  `robots.txt` that disallows everything but LinkedIn's crawler
  (`LinkedInBot`, owner 2026-11-22), which reads a shared link's page to
  build its preview card: shared by link, not by search. Every page
  carries the card's Open Graph tags (title and description, no image).
- **A banner** on every page: the real platform, your changes stay in your
  sandbox, a fictional company not affiliated with any real one.

- **The front door** (S-3b): signed out, the home page opens with what this
  is and four links - Architecture, Compliance, Operations, What is real -
  above the personas.
- **`/site/`** serves the packaged public edition to anyone (the auditor's
  `/audit/site/` stays): the package's page map is the allow-list, each
  page keeps its own hash-based Content Security Policy, and page views
  aren't audited (the request log has them).

- **The live posture and the newest public edition** (S-4c,
  `src/showcase.ts`): with `POSTURE_ACCOUNT` and `POSTURE_CONTAINER` set
  (prod: `stiaclabevidencewus`, prod-dr: `stiaclabevidencecnc`; both
  `public-showcase`), the app reads that container with its own identity
  (Storage Blob Data Reader on it alone). `posture/<date>-build<id>.json`
  is the nightly posture; `site/<snapshot>.json` is a deploy's manifest -
  every file's SHA-256 - and `/site/` serves the newest snapshot only when
  every file matches it, else the last good one, else the packaged copy.
  Everything there is write-once, so a file read once is cached for good;
  listings are re-read every 10 minutes. A failed read keeps the last good
  copy and is logged as `showcase.read-failed`.
- **Frozen** (wind-down W-2, ADR-0016): with no posture storage set and a
  `frozen/` folder in the package, the app serves that folder instead -
  the same layout as the container, the same checks (every site file
  against its manifest's SHA-256, all or nothing), read once. The build
  copies it from the region's evidence account: every posture file up to
  the one pinned in `frozen.json` (the last nightly run, #20261029.5) and
  the pinned public edition (the last the running platform published,
  2026-10-30-build459-c30d20e), and fails on any mismatch. The strip and
  `/posture` then say "Final measurement ... as operated through" its date,
  never "stale".
- **Layout C** (owner, 2026-10-27): a navigation bar (Home, Compliance,
  Architecture, Operations, Posture, Review platform) and the posture
  strip (Azure Policy, inherited findings, drift, legal holds, nightly
  checks, the time of the check - red after 36 hours, unless frozen) on
  every page,
  including the public edition's (the builder leaves `<!--posture-strip-->`
  outside the page's hashed blocks); the front door's cards two by two,
  Compliance first.
- **`/posture`** (anyone): the newest file's every number, the inherited
  policy disclosed, the file's name and SHA-256, and the last 30 nights.
  Before the first nightly file it says so - it never shows a number it
  can't back.

The pipeline's prod and DR smoke tests run with `--showcase` and check the
banner, the header, `robots.txt`, the front door, three `/site/` pages,
the navigation bar and strip, and `/posture`.

## The audit workspace (PR 07-8e)

The auditor persona's `/audit` (design section 5.6). The package brings
three inputs, put there by the pipeline's build stage:

| In the package | From |
|---|---|
| `site/` | The compliance site's **public edition** Validate built from this commit (`Build-ComplianceSite.ps1 -Edition Public`, checked by `Test-PublicEdition.ps1`; S-3a) - the private edition is the audit record in the evidence snapshots |
| `register.json` | Prod's matter register (`terraform/environments/prod-matters.json`) |
| `evidence/tests.json` | This build's test results (`npm run test:evidence`) |

The rest is live: audit events, productions, approvals and links from the
store, and each matter container's legal hold from Azure (Get Container
Properties; `role-iaclab-review-app` reads container properties, nothing
more). A local run has none of the three files; the workspace says so.
Every view is an `audit.viewed` event.
