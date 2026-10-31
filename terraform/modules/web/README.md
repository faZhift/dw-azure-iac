# terraform/modules/web

One environment's **App Service plan and review app** (stage 07,
[design](../../../docs/design-stage-07-review-platform.md) sections 3, 4, 8
and 9). Called by `environments/test` (PR 07-8b) and `environments/prod`
(PR 07-8c2: B1, VNet-integrated, `STORE=azure`). The app's code is
`app/review/`; prod deploys it only with the owner's approval.

| Resource | Name (test) | Notes |
|---|---|---|
| App Service plan | `asp-iaclab-prod-wus` | Linux; F1 in prod since wind-down W-5 (B1 before; F1 in test until W-4), B1 in prod-dr |
| Review app | `app-iaclab-review-test-wus` | Node 24 LTS, `node src/server.ts`; the package runs read-only (`WEBSITE_RUN_FROM_PACKAGE=1`) |
| Diagnostic setting | `diag-to-log-iaclab-<env>-wus` | AppServiceHTTPLogs, ConsoleLogs (the app's audit events), AppLogs, AuditLogs, IPSecAuditLogs, PlatformLogs; prod also to the write-once archive |

## Secure by default

- **Inbound closed until the public edition** (decision D2): the main
  site admits the owner's address (`ADMIN_IP_ADDRESS`, a Library secret,
  never in the repository) and the agent subnet of the app's region;
  everything else gets 403. The deployment (SCM) site admits only the
  agent subnet.
- **HTTPS only, TLS 1.2, HTTP/2, FTP off, remote debugging off.**
- **No basic-auth publishing** (FTP and Web Deploy credentials off): the
  pipeline deploys with its own identity's token (OneDeploy).
- **No secrets**: identities for every Azure call; test's app reaches
  nothing in Azure, so its system-assigned identity holds no role. Prod
  attaches the user-assigned `id-iaclab-review-prod-wus` (tier 0), and
  integrates with `subnet-app`, whose NSG allows only SQL and Storage.

## Accepted findings (reviewed skips in `main.tf`)

| Check | Why |
|---|---|
| CKV_AZURE_211, 212, 225 | Plan tier, instance count, zone redundancy: lab budget (F1 prod since W-5, B1 prod-dr; design section 15) |
| CKV_AZURE_214 | Always on: set for every tier but F1, which can't |
| CKV_AZURE_13, 16, 17 | App Service authentication, Entra registration, client certificates: the tenant forbids app registrations; simulated personas instead |
| CKV_AZURE_222 | Public endpoint kept, closed by access restrictions until the public edition |
| CKV_AZURE_88 | No Azure Files mount: the package is read-only, documents live in the matter account |
