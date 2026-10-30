# Architecture

DW Security Services, LLC is a fictional eDiscovery provider; the platform
on this page is real, built and changed only as Terraform code through
pull requests, and running in Azure today. This page is the overview: each
choice links to the decision record that explains it, and the compliance
site maps every control to the frameworks it satisfies.

## The platform at a glance

<figure class="diagram">
<svg viewBox="0 0 1000 640" width="100%" role="img" aria-labelledby="ar-t ar-d" xmlns="http://www.w3.org/2000/svg">
<title id="ar-t">The platform: regions, networks and services</title><desc id="ar-d">West US is primary. The review app runs on App Service, integrated into the prod internal network's app subnet, whose security group allows only SQL and Storage outbound. It reaches Azure SQL through a private endpoint in the data subnet, and the matter storage account through a service endpoint. Keys, secrets, logs with a write-once archive, and write-once evidence sit beside it. Canada Central is the recovery region with its own network, vaults, logs and evidence, a SQL server ready for geo-restore and a review app created only in a drill or failover; that app reads matter storage's read-only secondary in East US. Each region runs its own Managed DevOps Pool. Visitors reach the app over HTTPS; the owner's PC runs tier 0 only.</desc>
<style>.dg-box{fill:var(--card);stroke:var(--line);stroke-width:1.2}.dg-real{fill:var(--brand-tint,var(--card));stroke:var(--brand,var(--accent));stroke-width:2}.dg-ext{fill:var(--bg);stroke:var(--muted);stroke-width:1.2}.dg-zone{fill:none;stroke:var(--muted);stroke-width:1.2;stroke-dasharray:6 4}.dg-zin{fill:none;stroke:var(--brand,var(--accent));stroke-width:1.6;stroke-dasharray:6 4}.dg-t{font:12px system-ui,-apple-system,"Segoe UI",sans-serif;fill:var(--fg)}.dg-b{font-weight:600}.dg-z{font:600 11px system-ui,-apple-system,"Segoe UI",sans-serif;fill:var(--muted)}.dg-a{stroke:var(--brand,var(--accent));stroke-width:1.8;fill:none}.dg-m{fill:var(--brand,var(--accent))}</style>
<defs><marker id="ar-arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path class="dg-m" d="M0,0 L10,5 L0,10 z"/></marker></defs>
<rect class="dg-zone" x="10" y="30" width="165" height="430" rx="10"/>
<text class="dg-z" x="20" y="47">OUTSIDE AZURE</text>
<rect class="dg-ext" x="22" y="70" width="141" height="58" rx="6"/>
<text class="dg-t dg-b" x="92" y="94" text-anchor="middle">Visitor (browser)</text>
<text class="dg-t" x="92" y="111" text-anchor="middle">HTTPS only, TLS 1.2</text>
<rect class="dg-ext" x="22" y="200" width="141" height="74" rx="6"/>
<text class="dg-t dg-b" x="92" y="222" text-anchor="middle">Azure DevOps</text>
<text class="dg-t" x="92" y="239" text-anchor="middle">repository, PRs,</text>
<text class="dg-t" x="92" y="255" text-anchor="middle">approval gates</text>
<rect class="dg-ext" x="22" y="340" width="141" height="90" rx="6"/>
<text class="dg-t dg-b" x="92" y="362" text-anchor="middle">Owner's PC</text>
<text class="dg-t" x="92" y="379" text-anchor="middle">tier 0 only:</text>
<text class="dg-t" x="92" y="395" text-anchor="middle">identities, roles,</text>
<text class="dg-t" x="92" y="411" text-anchor="middle">agent image</text>
<rect class="dg-zone" x="190" y="30" width="515" height="430" rx="10"/>
<text class="dg-z" x="200" y="47">WEST US - PRIMARY (DEV, TEST, PROD)</text>
<rect class="dg-zin" x="205" y="60" width="270" height="235" rx="10"/>
<text class="dg-z" x="215" y="77">PROD INTERNAL VNET 10.5.0.0/16</text>
<rect class="dg-real" x="218" y="88" width="244" height="92" rx="6"/>
<text class="dg-t dg-b" x="340" y="108" text-anchor="middle">Review app (App Service B1)</text>
<text class="dg-t" x="340" y="125" text-anchor="middle">subnet-app 10.5.1.0/24, VNet-integrated</text>
<text class="dg-t" x="340" y="141" text-anchor="middle">own identity, no secrets</text>
<text class="dg-t" x="340" y="157" text-anchor="middle">NSG: only SQL and Storage outbound</text>
<rect class="dg-box" x="218" y="200" width="244" height="80" rx="6"/>
<text class="dg-t dg-b" x="340" y="222" text-anchor="middle">SQL private endpoint</text>
<text class="dg-t" x="340" y="239" text-anchor="middle">subnet-data 10.5.2.0/24</text>
<text class="dg-t" x="340" y="255" text-anchor="middle">private DNS, this VNet only</text>
<rect class="dg-box" x="490" y="62" width="200" height="62" rx="6"/>
<text class="dg-t dg-b" x="590" y="83" text-anchor="middle">Azure SQL Database</text>
<text class="dg-t" x="590" y="100" text-anchor="middle">Entra-only; append-only</text>
<text class="dg-t" x="590" y="115" text-anchor="middle">ledger tables; alias</text>
<rect class="dg-real" x="490" y="134" width="200" height="62" rx="6"/>
<text class="dg-t dg-b" x="590" y="155" text-anchor="middle">Matter storage</text>
<text class="dg-t" x="590" y="172" text-anchor="middle">container + key per matter,</text>
<text class="dg-t" x="590" y="187" text-anchor="middle">legal holds, RA-GRS</text>
<rect class="dg-box" x="490" y="206" width="200" height="48" rx="6"/>
<text class="dg-t dg-b" x="590" y="226" text-anchor="middle">Key Vaults</text>
<text class="dg-t" x="590" y="243" text-anchor="middle">matter keys; secrets</text>
<rect class="dg-box" x="490" y="264" width="200" height="48" rx="6"/>
<text class="dg-t dg-b" x="590" y="284" text-anchor="middle">Log Analytics</text>
<text class="dg-t" x="590" y="301" text-anchor="middle">+ write-once archive</text>
<rect class="dg-box" x="490" y="322" width="200" height="48" rx="6"/>
<text class="dg-t dg-b" x="590" y="342" text-anchor="middle">Evidence store</text>
<text class="dg-t" x="590" y="359" text-anchor="middle">write-once, 365 days</text>
<rect class="dg-box" x="205" y="320" width="270" height="62" rx="6"/>
<text class="dg-t dg-b" x="340" y="342" text-anchor="middle">Managed DevOps Pool</text>
<text class="dg-t" x="340" y="359" text-anchor="middle">VNet 10.20.0.0/24, golden image</text>
<text class="dg-t" x="340" y="375" text-anchor="middle">runs every tier-1 stage</text>
<text class="dg-t" x="447" y="420" text-anchor="middle">Every storage account and Key Vault: firewall Deny,</text>
<text class="dg-t" x="447" y="437" text-anchor="middle">identity-only access (no keys), delete lock, diagnostics</text>
<rect class="dg-zone" x="720" y="30" width="270" height="430" rx="10"/>
<text class="dg-z" x="730" y="47">CANADA CENTRAL - RECOVERY</text>
<rect class="dg-box" x="733" y="62" width="244" height="80" rx="6"/>
<text class="dg-t dg-b" x="855" y="84" text-anchor="middle">Cold review app</text>
<text class="dg-t" x="855" y="101" text-anchor="middle">VNet 10.9.0.0/16; created only</text>
<text class="dg-t" x="855" y="117" text-anchor="middle">by a drill or failover PR</text>
<rect class="dg-box" x="733" y="154" width="244" height="64" rx="6"/>
<text class="dg-t dg-b" x="855" y="176" text-anchor="middle">SQL server</text>
<text class="dg-t" x="855" y="193" text-anchor="middle">geo-restore target; the alias</text>
<text class="dg-t" x="855" y="208" text-anchor="middle">moves here in a failover</text>
<rect class="dg-box" x="733" y="230" width="244" height="64" rx="6"/>
<text class="dg-t dg-b" x="855" y="252" text-anchor="middle">Own vaults, logs, archive</text>
<text class="dg-t" x="855" y="269" text-anchor="middle">and evidence store; secrets</text>
<text class="dg-t" x="855" y="284" text-anchor="middle">written to both regions</text>
<rect class="dg-box" x="733" y="306" width="244" height="48" rx="6"/>
<text class="dg-t dg-b" x="855" y="326" text-anchor="middle">Managed DevOps Pool</text>
<text class="dg-t" x="855" y="343" text-anchor="middle">VNet 10.21.0.0/24</text>
<rect class="dg-ext" x="733" y="368" width="244" height="64" rx="6"/>
<text class="dg-t dg-b" x="855" y="390" text-anchor="middle">Matter storage secondary</text>
<text class="dg-t" x="855" y="407" text-anchor="middle">East US, read-only: the DR app</text>
<text class="dg-t" x="855" y="422" text-anchor="middle">reads documents and holds here</text>
<path class="dg-a" marker-end="url(#ar-arrow)" d="M163,99 L216,120"/>
<path class="dg-a" marker-end="url(#ar-arrow)" d="M340,180 L340,198"/>
<path class="dg-a" marker-end="url(#ar-arrow)" d="M462,232 L488,96"/>
<path class="dg-a" marker-end="url(#ar-arrow)" d="M462,140 L488,162"/>
<path class="dg-a" marker-end="url(#ar-arrow)" d="M163,240 L203,345"/>
<rect class="dg-zone" x="10" y="478" width="980" height="152" rx="10"/>
<text class="dg-z" x="20" y="495">SUBSCRIPTION-WIDE</text>
<text class="dg-t" x="24" y="520"><tspan class="dg-b">Azure Policy:</tspan> report-only benchmark assignments for every framework that Azure measures, and deny guardrails G1-G10 that refuse</text>
<text class="dg-t" x="24" y="537">insecure settings from anyone - the pipeline, the portal or the CLI.</text>
<text class="dg-t" x="24" y="562"><tspan class="dg-b">Terraform state</tspan> in three regions (West US, Canada Central, North Central US), each chain at home and copied to the other two after every apply.</text>
<text class="dg-t" x="24" y="587"><tspan class="dg-b">Identity:</tspan> no app registrations (the hosting tenant forbids them) - managed identities everywhere; people hold data roles just in time (PIM).</text>
<text class="dg-t" x="24" y="612"><tspan class="dg-b">Alerts</tspan> to the owner on security changes, denied requests and the log cap; a nightly run checked for drift and re-proved the controls until 2026-10-29.</text>
</svg>
</figure>

## Principles, and the decisions behind them

| Principle | How it shows | Decision |
|---|---|---|
| Only the pipeline changes Azure | Every change is a pull request with a dry run; people are read-only | [ADR-0001](adr/0001-pipeline-first-only-the-pipeline-changes-azure.md) |
| Deploying is separate from granting access | Tier 0 (identities, roles, the agents themselves) is applied only from the owner's PC; the pipeline can't change its own permissions | [ADR-0006](adr/0006-tier-zero-separates-deploying-from-granting.md) |
| No keys, only identities | Storage, SQL and Key Vault accept Microsoft Entra ID only; the app holds no secret at all | [ADR-0005](adr/0005-key-less-identity-only-data-access.md) |
| Deny by default on the network | Firewalls on every data service; service endpoints, a private endpoint for prod SQL | [ADR-0008](adr/0008-firewalls-with-service-endpoints.md) |
| Measure everything, deny what already passes | Report-only assignments for every framework; a check becomes a deny guardrail once everything passes it | [ADR-0009](adr/0009-report-everything-deny-what-passes.md) |
| Recover by geo-restore behind a fixed address | The database comes back in Canada Central; a DNS alias keeps the address | [ADR-0004](adr/0004-disaster-recovery-by-geo-restore.md) |
| State follows its failure domain | Each region's state lives in that region, with copies in the other two | [ADR-0003](adr/0003-state-follows-its-failure-domain.md), [ADR-0013](adr/0013-state-replicas-copied-by-the-pipeline.md) |
| A golden agent image | Pipeline agents boot from an image built, scanned and approved by PR | [ADR-0007](adr/0007-golden-agent-image.md) |
| Compliance as code | One control catalog keyed to NIST SP 800-53, mapped to every framework; a risk register with an enforced appetite | [ADR-0010](adr/0010-one-control-catalog-keyed-to-nist.md), [ADR-0011](adr/0011-risk-register-as-code.md) |
| Matters as containers, holds as code | A container and a key per matter; legal holds placed by PR and enforced by Azure; disposal by crypto-shredding | [ADR-0014](adr/0014-matters-as-containers-holds-as-code.md) |
| A public showcase with private writes | Visitors see the real platform; what they change stays in their own sandbox | [ADR-0015](adr/0015-a-public-showcase-with-private-writes.md) |

Every decision record: [the index](adr/README.md).

## Identity tiers

| Tier | Who | Can do | Can't do |
|---|---|---|---|
| 0 | The owner, from the owner's PC, with multi-factor authentication | Create identities, grant roles, build the agent image, manage the agents | Hold standing data access: data roles are PIM-eligible for at most 4 hours |
| 1 | The pipeline's managed identities (one per region) | Deploy and change every resource; write state and evidence | Grant any role, change identities or their own agents, read tier-0 state - proven on every run by the Access checks stage |
| Workload | One user-assigned identity per app and per matter account | Exactly what that workload needs (for the app: read documents, create productions, read holds) | Anything else; they exist before the app, so no deploy can widen them |

## Data protection

- **In transit:** HTTPS only, TLS 1.2 or later, on every service; deny
  guardrails refuse anything weaker.
- **At rest:** platform encryption everywhere; matter data also under its
  own customer-managed key, over infrastructure encryption.
- **Write-once:** audit logs (archive), compliance evidence and the
  database's long-term backups are under locked immutability policies
  that no one, the owner included, can shorten or remove.
- **Tamper-evident work product:** coding, productions and audit events
  are append-only SQL ledger tables.

## How a change reaches production

<figure class="diagram">
<svg viewBox="0 0 1000 300" width="100%" role="img" aria-labelledby="pl-t pl-d" xmlns="http://www.w3.org/2000/svg">
<title id="pl-t">The change pipeline</title><desc id="pl-d">A pull request is validated (format, Checkov, the compliance catalog, the public edition's leak check, the app's tests) and dry-run against every root it touches. Merging deploys: dev and test apply automatically, then the owner approves each gate - production, recovery region, tier 0, the agent image and the production app. Smoke tests prove the result, and a write-once evidence snapshot is published. Every night at 07:00 UTC the pipeline plans every root to detect drift and re-runs the control checks.</desc>
<style>.dg-box{fill:var(--card);stroke:var(--line);stroke-width:1.2}.dg-real{fill:var(--brand-tint,var(--card));stroke:var(--brand,var(--accent));stroke-width:2}.dg-zone{fill:none;stroke:var(--muted);stroke-width:1.2;stroke-dasharray:6 4}.dg-t{font:12px system-ui,-apple-system,"Segoe UI",sans-serif;fill:var(--fg)}.dg-b{font-weight:600}.dg-z{font:600 11px system-ui,-apple-system,"Segoe UI",sans-serif;fill:var(--muted)}.dg-a{stroke:var(--brand,var(--accent));stroke-width:1.8;fill:none}.dg-m{fill:var(--brand,var(--accent))}</style>
<defs><marker id="pl-arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path class="dg-m" d="M0,0 L10,5 L0,10 z"/></marker></defs>
<rect class="dg-box" x="10" y="30" width="150" height="120" rx="6"/>
<text class="dg-t dg-b" x="85" y="52" text-anchor="middle">Pull request</text>
<text class="dg-t" x="85" y="72" text-anchor="middle">one change,</text>
<text class="dg-t" x="85" y="88" text-anchor="middle">described, linked</text>
<text class="dg-t" x="85" y="104" text-anchor="middle">to its controls</text>
<rect class="dg-box" x="185" y="30" width="180" height="120" rx="6"/>
<text class="dg-t dg-b" x="275" y="52" text-anchor="middle">Validate</text>
<text class="dg-t" x="275" y="72" text-anchor="middle">fmt, Checkov,</text>
<text class="dg-t" x="275" y="88" text-anchor="middle">compliance catalog,</text>
<text class="dg-t" x="275" y="104" text-anchor="middle">public leak check,</text>
<text class="dg-t" x="275" y="120" text-anchor="middle">app tests</text>
<rect class="dg-box" x="390" y="30" width="160" height="120" rx="6"/>
<text class="dg-t dg-b" x="470" y="52" text-anchor="middle">Dry run</text>
<text class="dg-t" x="470" y="72" text-anchor="middle">a plan of every</text>
<text class="dg-t" x="470" y="88" text-anchor="middle">root it touches;</text>
<text class="dg-t" x="470" y="104" text-anchor="middle">merged only when</text>
<text class="dg-t" x="470" y="120" text-anchor="middle">green</text>
<rect class="dg-box" x="575" y="30" width="160" height="120" rx="6"/>
<text class="dg-t dg-b" x="655" y="52" text-anchor="middle">Merge = deploy</text>
<text class="dg-t" x="655" y="72" text-anchor="middle">dev and test</text>
<text class="dg-t" x="655" y="88" text-anchor="middle">apply on their own,</text>
<text class="dg-t" x="655" y="104" text-anchor="middle">with smoke tests</text>
<rect class="dg-real" x="760" y="30" width="230" height="120" rx="6"/>
<text class="dg-t dg-b" x="875" y="52" text-anchor="middle">Approval gates (owner)</text>
<text class="dg-t" x="875" y="72" text-anchor="middle">prod, recovery region, tier 0,</text>
<text class="dg-t" x="875" y="88" text-anchor="middle">agent image, prod app;</text>
<text class="dg-t" x="875" y="104" text-anchor="middle">a lifted delete lock needs a</text>
<text class="dg-t" x="875" y="120" text-anchor="middle">second, manual verification</text>
<path class="dg-a" marker-end="url(#pl-arrow)" d="M160,90 L183,90"/>
<path class="dg-a" marker-end="url(#pl-arrow)" d="M365,90 L388,90"/>
<path class="dg-a" marker-end="url(#pl-arrow)" d="M550,90 L573,90"/>
<path class="dg-a" marker-end="url(#pl-arrow)" d="M735,90 L758,90"/>
<rect class="dg-real" x="575" y="180" width="415" height="60" rx="6"/>
<text class="dg-t dg-b" x="782" y="203" text-anchor="middle">Smoke tests, then a write-once evidence snapshot</text>
<text class="dg-t" x="782" y="221" text-anchor="middle">of the compliance site and Azure Policy results, in both regions</text>
<path class="dg-a" marker-end="url(#pl-arrow)" d="M875,150 L875,178"/>
<rect class="dg-zone" x="10" y="180" width="540" height="110" rx="10"/>
<text class="dg-z" x="20" y="197">EVERY NIGHT, 07:00 UTC</text>
<text class="dg-t" x="24" y="222">Plan every root: any difference from the code is drift and fails the run.</text>
<text class="dg-t" x="24" y="242">Re-prove: legal holds match the register, closed matters are gone, SQL</text>
<text class="dg-t" x="24" y="262">firewall rules are only Terraform's, every policy finding is fixed or</text>
<text class="dg-t" x="24" y="282">exempted, state copies match their home, the app builds and passes.</text>
</svg>
</figure>

The full procedure, change classes and emergency changes are in
{{link:PROC-CHANGE}}; every merged change is listed in {{link:GEN-CHANGELOG}}.

## Read further

- {{link:SYS-DESCRIPTION}} and {{link:SYS-DATA-FLOW}}: the boundary, and
  where client data goes.
- [Operations](operations.md): gates, nightly checks, disaster recovery,
  incidents and what was learned.
- The designs: [the review platform](design-stage-07-review-platform.md)
  and [the showcase](design-showcase.md).
