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
| `src/tokens.ts` | Microsoft Entra tokens: App Service's managed identity, or `az` on a pipeline agent - never a password or key |
| `db/migrations/*.sql` | The database's tables, applied by `scripts/Update-ReviewDatabase.ps1` (each recorded with its SHA-256; applied ones are never changed) |
| `test/integration.test.ts` | The Azure store against dev (test matter `dw-2026-9002`), run by the pipeline after each deploy; skipped elsewhere |
| `test/wall.test.ts` | **The ethical-wall test**: every persona against every document of every matter, with expectations built independently from the raw data |
| `test/server.test.ts` | The same over real HTTP, plus sign-in, headers, masking and the audit log |
| `scripts/smoke.ts` | The pipeline's smoke test of a deployed app |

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
naming the user-assigned identity; or `azure-cli`). Coding and audit events
go to **append-only ledger tables**: SQL refuses any update or delete, for
everyone, and a change of mind is a new row.
