# app/review - the DW review platform

The mock eDiscovery review app (stage 07,
[design](../../docs/design-stage-07-review-platform.md) section 5).
Synthetic data only, simulated accounts.

Node.js 24 runs the TypeScript directly (type stripping): there is no
build output. No web framework, and in this version no runtime package at
all - only `typescript` and `@types/node` for the type check. Every
package is pinned with its integrity hash in `package-lock.json`.

| Path | What |
|---|---|
| `src/server.ts` | The HTTP server: routes, security headers, the cross-site request check |
| `src/wall.ts` | **The ethical wall**: what each persona may see, decided before anything is read |
| `src/personas.ts` | The simulated sign-in's personas, built from the matters |
| `src/sessions.ts` | Server-side sessions (only a random ID in the cookie) |
| `src/audit.ts` | Audit events: one JSON line each, to Log Analytics |
| `src/mask.ts` | Card numbers masked to their last four digits |
| `src/data.ts` | The matters (in test: the synthetic files bundled in the package) |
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

`STORE=memory` (test, and local runs): the bundled synthetic matters and
in-memory sessions. Production's store (SQL for sessions, coding and the
audit ledger; the matter account for documents) arrives in PR 07-8c.
