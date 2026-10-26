# ADR-0015: A public showcase with private writes

| | |
|---|---|
| Status | Accepted |
| Date | 2026-10-25 |
| Area | Program, publication |
| Decided by | System owner |
| Evidence | [Showcase design](../design-showcase.md); built by PRs S-1 to S-5 |

## Context

The platform exists to show architecture, governance, risk and compliance
(GRC) and engineering practice to potential employers (owner,
2026-10-25). Until now the production review app admitted only the
owner's address and the pipeline's agents (stage 07 decision D2), and the
compliance site inside it was reachable only by signing in as the
auditor - an employer given the link saw 403.

Facts found in the pre-flight that constrain the choice:

- The compliance site is already built per commit and served by the
  production app, so the showcase needs no new web app, plan or domain.
- The records name the hosting university, a university staff account
  (incident IR-2026-001) and real Azure IDs; several frameworks' text is
  licensed.
- Coding and productions write to append-only ledger tables and to
  containers under legal hold: neither can ever be cleaned.
- The app can't reach Azure Resource Manager (its subnet allows only SQL
  and Storage out), so it can't fetch live Azure results itself.
- A web application firewall (Azure Front Door) costs about $35 a month,
  a third of the budget.

## Decision

- **The production review app becomes the public showcase** (S-D1):
  anyone with the link can open it; the deployment endpoint stays
  agent-only. The door opens in the last pull request, after the owner
  has reviewed everything at the owner's address.
- **Visitors' writes are private** (S-D2): every visitor reads the real
  production data, but coding decisions and productions stay in a
  sandbox tied to the session. Metadata-only audit events stay real.
- **A public edition of the compliance site**, built from the same
  commit through a reviewed publication filter (S-D3): people and
  organizations as roles, no IDs or addresses, licensed text as IDs only,
  and a leak check that fails the build. The private edition remains the
  audit record.
- **Live posture is pushed, not pulled** (S-D4): the nightly run writes a
  posture file to the write-once evidence accounts, and the app reads the
  newest with a read-only role on that one container.
- **Abuse is bounded in the app:** per-address rate limits, request size
  limits, no uploads, `noindex`, a request-spike alert; the fixed-price
  B1 plan bounds compute cost.

## Consequences

- **An employer can verify instead of trust:** every live number names
  the write-once record it came from.
- **The real ledger stays clean:** nothing a stranger types is stored.
  The price: visitors can't leave work for each other, and the production
  ledger grows only from the pipeline and earlier records; the real write
  path is proven in dev on every deploy.
- **No web application firewall:** application-layer floods are met by
  rate limits on one instance, so a determined flood can make the site
  slow or unavailable (R-30). Accepted for a portfolio; recorded as a
  budget gap under SC-5.
- **More is public:** resource names, address ranges and the design are
  readable by anyone (R-31). None of them grants access: every data path
  is identity-only behind firewalls that deny by default.
- **Every new document passes the filter:** a term the filter doesn't
  know fails the build, which is the point (AC-22).

## Alternatives considered

- **A separate public site app** (the tabled public edition): a second
  plan in each region, about $15 to $28 a month more, and two copies of
  the same site. Superseded by stage 07's decision D8.
- **An access code per employer:** less exposure, but one more step for
  every visitor and codes to manage. Rejected (owner, 2026-10-25).
- **Read-only visitors:** simplest, but hides the review workflow, the
  thing the platform does. Rejected.
- **Real visitor writes:** permanent, undeletable content from strangers
  in an append-only ledger. Rejected.
- **Per-deploy posture only:** no new infrastructure, but the numbers
  could be weeks old. Rejected.
- **Azure Front Door with a web application firewall:** about $35 a
  month. Rejected for budget; revisit if the site is abused.
