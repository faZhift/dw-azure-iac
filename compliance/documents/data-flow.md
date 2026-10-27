# Client data flow and trust boundaries

> **Status: as built** (2026-10-26, stage 07 complete; design approved by the system owner 2026-10-15). Intake and processing (flows 2-4) are designed, not built - dashed in the diagram and marked in section 2; changed only through pull requests.

How a client's data moves through DW Security Services, from the custodian
to the court, and what protects it at each step. The platform's own
administrative flows - deployment, logs, backups, state - are already built
and described in {{link:SYS-DESCRIPTION}}.

## 1. Diagram

<!--DATAFLOW-->
<figure class="diagram">
<svg viewBox="0 0 1000 580" width="100%" role="img" aria-labelledby="dg-Cli-t dg-Cli-d" xmlns="http://www.w3.org/2000/svg">
<title id="dg-Cli-t">Client data flow and trust boundaries</title><desc id="dg-Cli-d">Data flows from clients and custodians (1) to the forensics lab, (2) to write-once intake storage, (3) to an isolated processing sandbox, (4) into one matter&#x27;s storage and database, where (5) reviewers work through the review application with MFA and no downloads; (6) productions are built, (7) delivered by expiring link and (8) received by opposing counsel or regulators; (9) at matter close the matter is disposed of with a destruction certificate. Dashed boundaries mark the outside world, the forensics lab, the Azure platform, the processing sandbox and each matter. Intake storage and processing, drawn with dotted outlines, are designed but not built: the first version loads synthetic documents directly into each matter.</desc>
<style>.dg-box{fill:var(--card);stroke:var(--line);stroke-width:1.2}.dg-plan{fill:var(--bg);stroke:var(--muted);stroke-width:1.2;stroke-dasharray:3 3}.dg-real{fill:var(--brand-tint,var(--card));stroke:var(--brand,var(--accent));stroke-width:2}.dg-ext{fill:var(--bg);stroke:var(--muted);stroke-width:1.2}.dg-zone{fill:none;stroke:var(--muted);stroke-width:1.2;stroke-dasharray:6 4}.dg-zin{fill:none;stroke:var(--brand,var(--accent));stroke-width:1.6;stroke-dasharray:6 4}.dg-t{font:12px system-ui,-apple-system,"Segoe UI",sans-serif;fill:var(--fg)}.dg-b{font-weight:600}.dg-z{font:600 11px system-ui,-apple-system,"Segoe UI",sans-serif;fill:var(--muted)}.dg-line{stroke:var(--muted);stroke-width:1.2;fill:none}.dg-a{stroke:var(--brand,var(--accent));stroke-width:1.8;fill:none;marker-end:url(#dg-arrow)}.dg-n{font:700 11px system-ui,-apple-system,"Segoe UI",sans-serif;fill:var(--accent)}.dg-m{fill:var(--brand,var(--accent))}.dg-c{fill:var(--card);stroke:var(--brand,var(--accent));stroke-width:1.6}</style>
<defs><marker id="dg-arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path class="dg-m" d="M0,0 L10,5 L0,10 z"/></marker></defs>
<rect class="dg-zone" x="10" y="30" width="150" height="540" rx="10"/>
<text class="dg-z" x="20" y="47">OUTSIDE THE COMPANY</text>
<rect class="dg-zone" x="175" y="30" width="165" height="185" rx="10"/>
<text class="dg-z" x="185" y="47">FORENSICS LAB (PHYSICAL)</text>
<rect class="dg-zone" x="355" y="30" width="635" height="540" rx="10"/>
<text class="dg-z" x="365" y="47">AZURE PLATFORM</text>
<rect class="dg-zin" x="545" y="62" width="180" height="170" rx="10"/>
<text class="dg-z" x="555" y="79">B3 PROCESSING SANDBOX</text>
<rect class="dg-zin" x="740" y="62" width="240" height="432" rx="10"/>
<text class="dg-z" x="750" y="79">B4 ONE MATTER (PER MATTER)</text>
<path class="dg-a" d="M150,115 L185,115"/>
<circle class="dg-c" cx="166" cy="115" r="9"/>
<text class="dg-n" x="166" y="119" text-anchor="middle">1</text>
<path class="dg-a" d="M330,135 L365,135"/>
<circle class="dg-c" cx="347" cy="135" r="9"/>
<text class="dg-n" x="347" y="139" text-anchor="middle">2</text>
<path class="dg-a" d="M530,135 L555,135"/>
<circle class="dg-c" cx="541" cy="135" r="9"/>
<text class="dg-n" x="541" y="139" text-anchor="middle">3</text>
<path class="dg-a" d="M715,122 L750,122"/>
<circle class="dg-c" cx="730" cy="122" r="9"/>
<text class="dg-n" x="730" y="126" text-anchor="middle">4</text>
<path class="dg-a" d="M150,250 L750,250"/>
<circle class="dg-c" cx="450" cy="250" r="9"/>
<text class="dg-n" x="450" y="254" text-anchor="middle">5</text>
<path class="dg-a" d="M860,280 L860,300"/>
<circle class="dg-c" cx="880" cy="290" r="9"/>
<text class="dg-n" x="880" y="294" text-anchor="middle">6</text>
<path class="dg-a" d="M750,330 L545,330 L545,430"/>
<circle class="dg-c" cx="640" cy="330" r="9"/>
<text class="dg-n" x="640" y="334" text-anchor="middle">7</text>
<path class="dg-a" d="M455,460 L150,460"/>
<circle class="dg-c" cx="300" cy="460" r="9"/>
<text class="dg-n" x="300" y="464" text-anchor="middle">8</text>
<path class="dg-a" d="M860,360 L860,420"/>
<circle class="dg-c" cx="860" cy="390" r="9"/>
<text class="dg-n" x="860" y="394" text-anchor="middle">9</text>
<rect class="dg-ext" x="20" y="80" width="130" height="70" rx="6"/>
<text class="dg-t" x="85.0" y="104.0" text-anchor="middle">Client and</text>
<text class="dg-t" x="85.0" y="119.0" text-anchor="middle">custodians</text>
<text class="dg-t" x="85.0" y="134.0" text-anchor="middle">(source data)</text>
<rect class="dg-ext" x="20" y="205" width="130" height="70" rx="6"/>
<text class="dg-t dg-b" x="85.0" y="229.0" text-anchor="middle">Reviewers</text>
<text class="dg-t" x="85.0" y="244.0" text-anchor="middle">client attorneys,</text>
<text class="dg-t" x="85.0" y="259.0" text-anchor="middle">contract reviewers</text>
<rect class="dg-ext" x="20" y="430" width="130" height="70" rx="6"/>
<text class="dg-t dg-b" x="85.0" y="454.0" text-anchor="middle">Recipients</text>
<text class="dg-t" x="85.0" y="469.0" text-anchor="middle">opposing counsel,</text>
<text class="dg-t" x="85.0" y="484.0" text-anchor="middle">regulators, courts</text>
<rect class="dg-box" x="185" y="75" width="145" height="120" rx="6"/>
<text class="dg-t dg-b" x="257.5" y="109.0" text-anchor="middle">Collection</text>
<text class="dg-t" x="257.5" y="124.0" text-anchor="middle">forensic imaging</text>
<text class="dg-t" x="257.5" y="139.0" text-anchor="middle">SHA-256 at source</text>
<text class="dg-t" x="257.5" y="154.0" text-anchor="middle">evidence locker</text>
<text class="dg-t" x="257.5" y="169.0" text-anchor="middle">custody forms</text>
<rect class="dg-plan" x="365" y="75" width="165" height="120" rx="6"/>
<text class="dg-t dg-b" x="447.5" y="109.0" text-anchor="middle">Intake storage</text>
<text class="dg-t" x="447.5" y="124.0" text-anchor="middle">write-once</text>
<text class="dg-t" x="447.5" y="139.0" text-anchor="middle">hash re-verified</text>
<text class="dg-t" x="447.5" y="154.0" text-anchor="middle">quarantine until the</text>
<text class="dg-t" x="447.5" y="169.0" text-anchor="middle">manifest matches</text>
<text class="dg-z" x="447.5" y="188" text-anchor="middle">DESIGNED - NOT BUILT</text>
<rect class="dg-plan" x="555" y="92" width="160" height="130" rx="6"/>
<text class="dg-t dg-b" x="635.0" y="123.5" text-anchor="middle">Processing</text>
<text class="dg-t" x="635.0" y="138.5" text-anchor="middle">malware scan</text>
<text class="dg-t" x="635.0" y="153.5" text-anchor="middle">text extraction, OCR</text>
<text class="dg-t" x="635.0" y="168.5" text-anchor="middle">de-duplication</text>
<text class="dg-t" x="635.0" y="183.5" text-anchor="middle">PII, PHI and card</text>
<text class="dg-t" x="635.0" y="198.5" text-anchor="middle">number detection</text>
<text class="dg-z" x="635.0" y="215" text-anchor="middle">DESIGNED - NOT BUILT</text>
<rect class="dg-box" x="750" y="92" width="220" height="56" rx="6"/>
<text class="dg-t dg-b" x="860.0" y="116.5" text-anchor="middle">Matter storage</text>
<text class="dg-t" x="860.0" y="131.5" text-anchor="middle">write-once copies, legal hold</text>
<rect class="dg-box" x="750" y="158" width="220" height="56" rx="6"/>
<text class="dg-t dg-b" x="860.0" y="182.5" text-anchor="middle">Matter database</text>
<text class="dg-t" x="860.0" y="197.5" text-anchor="middle">coding, privilege log, audit</text>
<rect class="dg-box" x="750" y="224" width="220" height="56" rx="6"/>
<text class="dg-t dg-b" x="860.0" y="248.5" text-anchor="middle">Review application</text>
<text class="dg-t" x="860.0" y="263.5" text-anchor="middle">MFA, assigned matters, no download</text>
<rect class="dg-box" x="750" y="300" width="220" height="60" rx="6"/>
<text class="dg-t dg-b" x="860.0" y="326.5" text-anchor="middle">Production</text>
<text class="dg-t" x="860.0" y="341.5" text-anchor="middle">redaction, numbering, hashes</text>
<rect class="dg-box" x="750" y="420" width="220" height="60" rx="6"/>
<text class="dg-t dg-b" x="860.0" y="446.5" text-anchor="middle">Disposition at matter close</text>
<text class="dg-t" x="860.0" y="461.5" text-anchor="middle">destruction certificate</text>
<rect class="dg-box" x="455" y="430" width="180" height="60" rx="6"/>
<text class="dg-t dg-b" x="545.0" y="456.5" text-anchor="middle">Delivery</text>
<text class="dg-t" x="545.0" y="471.5" text-anchor="middle">expiring, logged link</text>
<rect class="dg-box" x="365" y="508" width="615" height="52" rx="6"/>
<text class="dg-t dg-b" x="672" y="529" text-anchor="middle">Shared platform controls (built today)</text>
<text class="dg-t" x="672" y="547" text-anchor="middle">Entra ID with MFA - Key Vault - every access logged - Azure Policy guardrails - no storage keys - TLS 1.2+</text>
</svg>
</figure>
<!--/DATAFLOW-->

Dashed lines are trust boundaries; the light blue ones are the boundaries the
platform enforces around untrusted content (B3) and around each matter
(B4). Numbers are the flows in section 2.

## 2. Flows

| # | From -> to | Data | Protection | Status |
|---|---|---|---|---|
| 1 | Custodian -> forensics lab | Devices, cloud-account exports, files | Signed custody form at hand-off; forensic image with a SHA-256 hash taken at source; evidence locker | Simulated (physical) |
| 2 | Forensics lab -> intake storage | Images, collected files and their manifest | Upload over TLS 1.2 or later with the examiner's own identity, no storage keys; the examiner can add but not change or delete; write-once storage | Designed, not built: intake is outside the first version's scope (owner, 2026-10-17); the pipeline loads the synthetic documents instead |
| 3 | Intake -> processing sandbox | Copies of the originals | Every hash re-verified against the manifest before processing; mismatches quarantined and reported; malware scan first; the sandbox has no internet access | Designed, not built (outside the first version's scope, as flow 2) |
| 4 | Processing -> the matter | Extracted text, metadata, detection results | Written only to that matter's storage and database; detections set the matter's labels (`phi`, `education-record`, `cardholder`, `pii`; {{link:POL-DATA}}) | Partly built: documents are written only to their matter's own container under its own key (PRs 150, 157); labels come from the synthetic matter's metadata, not from detection |
| 5 | Reviewers -> review application | Document views, coding decisions | Multi-factor authentication; access only to matters assigned after the conflicts check; view only, no download; every view logged | **Built** (PRs 159-162), sign-in simulated: personas instead of accounts, because the tenant forbids the app registrations Entra sign-in needs; access only to the persona's matters, enforced on the server and tested against every matter on every build; view only; every view an audit event in an append-only ledger table |
| 6 | Review -> production | Selected documents | Privilege and redaction checks; card numbers redacted ({{link:PCI-SCOPE}}); production numbering; SHA-256 of every file | **Built** (PR 166): privileged documents withheld and listed in a privilege log; card numbers redacted to their last four digits; Bates numbers; the SHA-256 of every file in a manifest |
| 7 | Production -> delivery | The production set | Built only on the client's approval; an expiring, single-purpose link | **Built** (PR 166): only after the client's attorney approves that exact manifest; the link carries only its ID, with a separate access code; 7 days by default, 14 at most |
| 8 | Delivery -> recipient | The production set | Recipient confirmed against the client's instruction (risk R-28); every download logged | Partly built (PR 166): every download recorded with its file's hash in an append-only ledger table; the recipient check against the client's instruction is a manual step (simulated) |
| 9 | Matter -> disposition | Everything in the matter | Legal hold checked first; deleted by reviewed PR; destruction certificate to the client ({{link:STD-RETENTION}}) | **Built and proven** on the dev canary (PR 154; certificate DW-CERT-0001 in {{link:REG-DISPOSITION}}) |
| - | Platform administration, deployment, logs, backups, state | Platform | {{link:SYS-DESCRIPTION}}, section 5 | **Built** |

## 3. Trust boundaries

| Boundary | Separates | What crosses it, and how it is checked |
|---|---|---|
| B1 | The outside world and the company | Contracts, custody forms and the client's manifest; reviewers and recipients only through authenticated, logged access |
| B2 | The forensics lab and the platform | Identity-authenticated upload; hash verification at intake |
| B3 | Untrusted content and everything else | Collections may carry malware (risk R-27): processing runs isolated, without internet access, and writes only to its matter |
| B4 | One matter and every other matter | No identity, network path or storage shared between matters (risk R-01); ethical walls from the conflicts check |
| B5 | The platform and the internet | Only the review application and production links face the internet; data services admit only named subnets ({{link:SYS-DESCRIPTION}}) |

**PCI DSS scope.** A matter labelled `cardholder` brings its B4 boundary,
the processing that touched it, the review application and the identities
and pipeline that administer them into the cardholder data environment;
B4 is what keeps every other matter out of scope ({{link:PCI-SCOPE}}).

## 4. Where each department works

| EDRM stage | Department ({{link:ORG-ROLES}}) | Flows |
|---|---|---|
| Information governance | The client; our retention and disposition rules ({{link:STD-RETENTION}}) | 9 |
| Identification | Client services, with the client's counsel | - |
| Preservation | Forensics lab; legal holds on the platform | 1, 9 |
| Collection | Forensics lab | 1, 2 |
| Processing | Data processing | 3, 4 |
| Review and analysis | Hosting and review, managed review | 5 |
| Production | Hosting and review | 6, 7, 8 |
| Presentation | The client's counsel (outside our scope) | - |

## 5. Industry guidance followed

Referenced, not reproduced (these are licensed or copyrighted works):

- **ISO/IEC 27037** - identifying, collecting, acquiring and preserving
  digital evidence: flows 1 to 3.
- **ISO/IEC 27050** (parts 1 to 4) - electronic discovery: the process as a
  whole.
- **EDRM** (Electronic Discovery Reference Model) - the stages in section 4.
- **The Sedona Principles** (The Sedona Conference) - proportional,
  defensible preservation and production.
- **NIST SP 800-86** - integrating forensic techniques into incident
  response: the forensics lab's procedures.

## 6. Related controls

{{control:PL-8}}
