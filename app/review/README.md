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
| `src/tokens.ts` | Microsoft Entra tokens: App Service's managed identity, or `az` on a pipeline agent - never a password or key |
| `db/migrations/*.sql` | The database's tables, applied by `scripts/Update-ReviewDatabase.ps1` (each recorded with its SHA-256; applied ones are never changed) |
| `test/integration.test.ts` | The Azure store against dev (test matter `dw-2026-9002`), run by the pipeline after each deploy; skipped elsewhere |
| `test/wall.test.ts` | **The ethical-wall test**: every persona against every document of every matter, with expectations built independently from the raw data |
| `test/server.test.ts` | The same over real HTTP, plus sign-in, headers, masking and the audit log |
| `test/productions.test.ts`, `test/production-flow.test.ts` | Productions without HTTP, then end to end over HTTP: who may do each step, 410 for revoked and expired links, no secret in the audit log |
| `scripts/smoke.ts` | The pipeline's smoke test of a deployed app; on test (`--productions`) a whole production too. It ends every session it opens |

## Run it locally

```bash
npm ci --ignore-scripts
npm run typecheck
npm test
npm start
```

Then open http://localhost:8080 and pick a persona.

## Stores

`STORE=memory` (test, and local runs): the bundled synthetic matters,
in-memory sessions and coding.

`STORE=azure` (production, PR 07-8c2; database users by SID with per-table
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

During a disaster-recovery drill (`DRILL_MODE=true`) productions are off
(503).
