# Organization, roles and separation of duties

> **Status: approved** by the system owner, 2026-10-15. Re-approved every year in the management review and whenever the organization changes; changed only through pull requests.

DW Security Services, LLC is documented as a complete eDiscovery provider.
**The departments and staff below are simulated; one real person, the
system owner, holds every role** ({{link:STMT-REAL-SIMULATED}}). The roles
the owner actually exercises in this lab are marked in the chart. The
separation of duties between people is therefore an accepted risk
({{link:REG-RISK-ACCEPT}}); the separation between *identities* - the
owner, the pipeline and the tier-0 controls - is built and tested.

## 1. Organization chart

<!--ORGCHART-->
<figure class="diagram">
<svg viewBox="0 0 1000 460" width="100%" role="img" aria-labelledby="dg-Org-t dg-Org-d" xmlns="http://www.w3.org/2000/svg">
<title id="dg-Org-t">Organization chart of DW Security Services, LLC</title><desc id="dg-Org-d">The managing member (CEO) leads six functions: operations (client services, forensics lab, data processing, hosting and review, managed review, support desk), technology (platform engineering), security (security and GRC), general counsel (contracts and BAAs, conflicts checks, privacy officer), finance (finance and billing, people operations) and sales. The CEO, technology, security, platform engineering and security and GRC roles are exercised for real by the system owner; the rest are simulated.</desc>
<style>.dg-box{fill:var(--card);stroke:var(--line);stroke-width:1.2}.dg-real{fill:var(--brand-tint,var(--card));stroke:var(--brand,var(--accent));stroke-width:2}.dg-ext{fill:var(--bg);stroke:var(--muted);stroke-width:1.2}.dg-zone{fill:none;stroke:var(--muted);stroke-width:1.2;stroke-dasharray:6 4}.dg-zin{fill:none;stroke:var(--brand,var(--accent));stroke-width:1.6;stroke-dasharray:6 4}.dg-t{font:12px system-ui,-apple-system,"Segoe UI",sans-serif;fill:var(--fg)}.dg-b{font-weight:600}.dg-z{font:600 11px system-ui,-apple-system,"Segoe UI",sans-serif;fill:var(--muted)}.dg-line{stroke:var(--muted);stroke-width:1.2;fill:none}.dg-a{stroke:var(--brand,var(--accent));stroke-width:1.8;fill:none;marker-end:url(#dg-arrow)}.dg-n{font:700 11px system-ui,-apple-system,"Segoe UI",sans-serif;fill:var(--accent)}.dg-m{fill:var(--brand,var(--accent))}.dg-c{fill:var(--card);stroke:var(--brand,var(--accent));stroke-width:1.6}</style>
<defs><marker id="dg-arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path class="dg-m" d="M0,0 L10,5 L0,10 z"/></marker></defs>
<path class="dg-line" d="M500,64 L500,87 M85,87 L910,87"/>
<path class="dg-line" d="M85,87 L85,110"/>
<path class="dg-line" d="M250,87 L250,110"/>
<path class="dg-line" d="M415,87 L415,110"/>
<path class="dg-line" d="M580,87 L580,110"/>
<path class="dg-line" d="M745,87 L745,110"/>
<path class="dg-line" d="M910,87 L910,110"/>
<path class="dg-line" d="M85,154 L85,410"/>
<path class="dg-line" d="M250,154 L250,180"/>
<path class="dg-line" d="M415,154 L415,180"/>
<path class="dg-line" d="M580,154 L580,272"/>
<path class="dg-line" d="M745,154 L745,226"/>
<path class="dg-line" d="M910,154 L910,180"/>
<rect class="dg-real" x="420" y="20" width="160" height="44" rx="6"/>
<text class="dg-t dg-b" x="500.0" y="38.5" text-anchor="middle">Managing member</text>
<text class="dg-t" x="500.0" y="53.5" text-anchor="middle">(CEO)</text>
<rect class="dg-box" x="10" y="110" width="150" height="44" rx="6"/>
<text class="dg-t dg-b" x="85.0" y="128.5" text-anchor="middle">Operations</text>
<text class="dg-t" x="85.0" y="143.5" text-anchor="middle">(COO)</text>
<rect class="dg-box" x="18" y="180" width="134" height="34" rx="6"/>
<text class="dg-t" x="85.0" y="201.0" text-anchor="middle">Client services</text>
<rect class="dg-box" x="18" y="226" width="134" height="34" rx="6"/>
<text class="dg-t" x="85.0" y="247.0" text-anchor="middle">Forensics lab</text>
<rect class="dg-box" x="18" y="272" width="134" height="34" rx="6"/>
<text class="dg-t" x="85.0" y="293.0" text-anchor="middle">Data processing</text>
<rect class="dg-box" x="18" y="318" width="134" height="34" rx="6"/>
<text class="dg-t" x="85.0" y="339.0" text-anchor="middle">Hosting and review</text>
<rect class="dg-box" x="18" y="364" width="134" height="34" rx="6"/>
<text class="dg-t" x="85.0" y="385.0" text-anchor="middle">Managed review</text>
<rect class="dg-box" x="18" y="410" width="134" height="34" rx="6"/>
<text class="dg-t" x="85.0" y="431.0" text-anchor="middle">Support desk</text>
<rect class="dg-real" x="175" y="110" width="150" height="44" rx="6"/>
<text class="dg-t dg-b" x="250.0" y="128.5" text-anchor="middle">Technology</text>
<text class="dg-t" x="250.0" y="143.5" text-anchor="middle">(CTO)</text>
<rect class="dg-real" x="183" y="180" width="134" height="34" rx="6"/>
<text class="dg-t" x="250.0" y="201.0" text-anchor="middle">Platform engineering</text>
<rect class="dg-real" x="340" y="110" width="150" height="44" rx="6"/>
<text class="dg-t dg-b" x="415.0" y="128.5" text-anchor="middle">Security</text>
<text class="dg-t" x="415.0" y="143.5" text-anchor="middle">(CISO)</text>
<rect class="dg-real" x="348" y="180" width="134" height="34" rx="6"/>
<text class="dg-t" x="415.0" y="201.0" text-anchor="middle">Security and GRC</text>
<rect class="dg-box" x="505" y="110" width="150" height="44" rx="6"/>
<text class="dg-t dg-b" x="580.0" y="136.0" text-anchor="middle">General counsel</text>
<rect class="dg-box" x="513" y="180" width="134" height="34" rx="6"/>
<text class="dg-t" x="580.0" y="201.0" text-anchor="middle">Contracts and BAAs</text>
<rect class="dg-box" x="513" y="226" width="134" height="34" rx="6"/>
<text class="dg-t" x="580.0" y="247.0" text-anchor="middle">Conflicts checks</text>
<rect class="dg-box" x="513" y="272" width="134" height="34" rx="6"/>
<text class="dg-t" x="580.0" y="293.0" text-anchor="middle">Privacy officer</text>
<rect class="dg-box" x="670" y="110" width="150" height="44" rx="6"/>
<text class="dg-t dg-b" x="745.0" y="128.5" text-anchor="middle">Finance</text>
<text class="dg-t" x="745.0" y="143.5" text-anchor="middle">(CFO)</text>
<rect class="dg-box" x="678" y="180" width="134" height="34" rx="6"/>
<text class="dg-t" x="745.0" y="201.0" text-anchor="middle">Finance and billing</text>
<rect class="dg-box" x="678" y="226" width="134" height="34" rx="6"/>
<text class="dg-t" x="745.0" y="247.0" text-anchor="middle">People operations</text>
<rect class="dg-box" x="835" y="110" width="150" height="44" rx="6"/>
<text class="dg-t dg-b" x="910.0" y="128.5" text-anchor="middle">Sales</text>
<text class="dg-t" x="910.0" y="143.5" text-anchor="middle">(vice president)</text>
<rect class="dg-box" x="843" y="180" width="134" height="34" rx="6"/>
<text class="dg-t" x="910.0" y="201.0" text-anchor="middle">Sales and accounts</text>
<rect class="dg-real" x="505" y="330" width="22" height="14" rx="3"/>
<text class="dg-t" x="535" y="342">Exercised for real in this lab (held by the system owner)</text>
<rect class="dg-box" x="505" y="356" width="22" height="14" rx="3"/>
<text class="dg-t" x="535" y="368">Simulated (described, not staffed)</text>
</svg>
</figure>
<!--/ORGCHART-->

The chief information security officer (CISO) reports to the managing
member, **not** to the chief technology officer (CTO): the function that
checks the platform is independent of the function that builds it.

## 2. Departments

Headcounts are simulated planning figures.

| Department | What it does | EDRM stage | Client data it handles | Staff |
|---|---|---|---|---|
| Client services (project management) | Opens matters, records the client's instructions and terms in the matter register, schedules work against court deadlines, the client's single point of contact | Identification | Matter terms; views review sets of its own matters | 6 |
| Forensics lab | Collects data from custodians' devices and cloud accounts, makes forensic images, hashes at source, keeps custody forms and the evidence locker | Preservation, collection | Original evidence, until intake | 5 |
| Data processing | Ingests collections, scans for malware, extracts text and metadata, runs OCR (optical character recognition), de-duplicates, detects personal, health and card data | Processing | Copies of originals, inside the processing sandbox | 6 |
| Hosting and review | Runs the review platform for each matter, sets up review batches, builds productions and delivers them | Review, analysis, production | Review sets and productions | 5 |
| Managed review | Review managers and contract reviewers (engaged through staffing agencies) who code documents for relevance and privilege | Review | Assigned matters only, view only | 4 managers; 20 to 60 reviewers by demand |
| Support desk | First-line help for client users and reviewers: sign-in, access requests, how-to questions | - | None by default; time-limited view with the client's approval | 3 |
| Platform engineering | Builds and runs the Azure platform as code: networks, identities, data services, the pipeline, recovery | All (infrastructure) | None by default; just-in-time, logged | 3 |
| Security and GRC (governance, risk and compliance) | Runs the security program: risk register, control catalog, monitoring, incident response, audits, supplier reviews | All (oversight) | Logs; content only in an investigation approved by general counsel | 2 |
| Legal (general counsel) | Contracts and business associate agreements, conflicts checks and ethical walls, legal holds, privilege questions, breach-notification decisions; the privacy officer sits here | Information governance | Matter terms | 3 |
| Finance and billing | Invoices by volume hosted and hours; the company takes no card payments | - | Matter metadata (sizes, page counts) only | 2 |
| People operations | Hiring, screening, training, onboarding and offboarding | - | None | 2 |
| Sales and accounts | Proposals, security questionnaires, account management | - | None | 4 |

EDRM is the Electronic Discovery Reference Model, the industry's standard
map of the eDiscovery process ({{link:SYS-DATA-FLOW}}).

## 3. Leadership and security roles

| Role | Accountable for | Required or expected by | Held in this lab by |
|---|---|---|---|
| Managing member (CEO, chief executive officer) | The company; approves policies and accepts risks in the exception band; executive responsibility for cardholder data | ISO/IEC 27001 clause 5.1; PCI DSS 12.4.1 | System owner |
| Chief operating officer (COO) | The service departments and their deadlines | - | Simulated |
| Chief technology officer (CTO) | The platform and every change to it | - | System owner |
| Chief information security officer (CISO) | The security program and risk management program; also the **HIPAA security official** | ISO/IEC 27001 clause 5.3; HIPAA 45 CFR 164.308(a)(2); NIST SP 800-53 PM-2, PM-29 | System owner |
| General counsel | Contracts, holds, privilege, conflicts, breach-notification decisions | - | Simulated (the owner is not a lawyer) |
| Privacy officer | Privacy program; routes data-subject requests and FERPA disclosures to the client ({{link:POL-PRIVACY}}) | ISO/IEC 27701 | Simulated |
| Chief financial officer (CFO) | Budget, billing, people operations | - | Simulated (the owner holds the $100 Azure for Students credit, for 12 months) |

## 4. Access by role

What each role can do with each kind of data or system. **Designed** for the
company; stage 07 builds the parts Azure can enforce and proves them with
tests. *Just-in-time* means the role must be activated, with a reason, for a
limited time, and every activation is logged.

| Role | Matter register | Intake originals | Processing sandbox | Review set | Productions | Legal holds | Platform admin | Security logs | Billing data |
|---|---|---|---|---|---|---|---|---|---|
| Client services | Manage | - | - | View (own matters) | Request | Request | - | - | Read |
| Forensic examiner | Read (own matters) | Add only | - | - | - | - | - | - | - |
| Processing analyst | Read | Read | Run | Read (quality check) | - | - | - | - | - |
| Hosting and review administrator | Read | - | - | Manage | Build | - | - | - | Read |
| Review manager | Read | - | - | View, assign batches | Request | - | - | - | - |
| Contract reviewer | - | - | - | View (assigned matters, no download) | - | - | - | - | - |
| Client user (external) | Read (own matter) | - | - | View (own matter) | Approve | Instruct | - | - | - |
| Support desk | Read (contacts) | - | - | Just-in-time view, with the client's approval | - | - | - | - | - |
| Platform engineer | - | Just-in-time | Infrastructure only | Just-in-time | - | Execute (reviewed PR) | Manage | Read | - |
| Security and GRC | Read | - | - | Just-in-time (investigation) | - | - | Read | Manage | - |
| General counsel | Manage (conflicts, terms) | - | - | - | Approve (privilege) | Approve | - | - | - |
| Finance and billing | Read (client, volumes) | - | - | - | - | - | - | - | Manage |
| Sales and accounts | Read (client names) | - | - | - | - | - | - | - | Read |
| People operations | - | - | - | - | - | - | - | - | - |

## 5. Separation-of-duties rules

| Rule | Duties kept apart | In this lab |
|---|---|---|
| SOD-01 | Whoever writes a change does not approve or deploy it alone | One person: accepted risk, compensated by a dry run and a recorded approval on every deploy ({{link:REG-RISK-ACCEPT}}) |
| SOD-02 | Platform engineers administer infrastructure but hold no standing access to client data | **Built:** the owner's data roles are just-in-time through Privileged Identity Management, at most 4 hours ({{link:POL-ACCESS}}) |
| SOD-03 | The deploying identities cannot change their own permissions, runners or tier-0 state | **Built and proven on every run** by the pipeline's access checks (stages 08b, 08d, 08g) |
| SOD-04 | Platform engineers cannot alter or purge the security logs that record their actions | Built: role-based access, plus a write-once copy of every production and shared log under a Locked 365-day policy that no Owner can shorten or remove (GAP-AU-IMMUTABLE closed 2026-10-25) |
| SOD-05 | The examiner who collects evidence does not verify it: intake re-checks every hash against the manifest automatically | Designed, not built: intake is outside the first version's scope (owner, 2026-10-17); the app checks every document against its SHA-256 on every read |
| SOD-06 | Reviewers cannot export or produce; productions are built by hosting on a written request and the client's approval | **Built** (PR 166): reviewers have no production rights; the case manager builds, the client's attorney approves that exact manifest - never the same persona - enforced by the app and recorded in append-only ledger tables; the written request is simulated |
| SOD-07 | A legal hold is placed or released only on the client's written instruction, approved by general counsel, executed by reviewed PR | **Built** for the PR step: holds are placed and released only by PR and enforced by Azure against everyone (PRs 150-153, 157; checked nightly until 2026-10-29); the instruction and general counsel's approval are simulated, recorded in the matter register |
| SOD-08 | Disposition: general counsel confirms no hold applies, platform engineering deletes, security checks the destruction certificate | **Built and proven** on the dev canary (PR 154): Terraform refuses to dispose of a held matter, the pipeline deletes, the owner's manual verification is the second approval, and the certificate is reviewed in its own PR ({{link:REG-DISPOSITION}}); general counsel is simulated |
| SOD-09 | Nobody is assigned to a matter until legal's conflicts check clears them; ethical walls keep them out of conflicting matters | Partly built: the ethical wall keeps each persona to its matters, enforced on the server and tested against every matter on every build (PR 159); the conflicts check is simulated - assignments are in code (tabletop finding F8) |
| SOD-10 | Sales, finance and people operations never see matter content | By design: those roles get no data access |
| SOD-11 | The CISO reports to the managing member, not the CTO | Simulated (one person) |

## 6. Position risk designations

Every position carries a risk designation that sets its screening before
access. Designations are reviewed every year and whenever a role changes.

| Designation | Positions | Why | Screening before access |
|---|---|---|---|
| High | Managing member, CTO, CISO, platform engineers, security and GRC, forensic examiners, hosting and review administrators | Privileged access to the platform, to all of a matter's data, or to evidence integrity | Identity verification, criminal background check, employment and education verification; re-screened every 5 years; conflicts declaration |
| Moderate | Client services, processing analysts, review managers, contract reviewers, support desk, general counsel and legal staff | Access limited to assigned matters | Identity verification and criminal background check; conflicts check for each matter; any client-specific requirement, such as HIPAA training |
| Low | Finance and billing, people operations, sales and accounts | No client data | Identity and employment verification |

In this lab the system owner is designated **High**; the screening actually
completed is recorded in {{link:POL-HR}} (GAP-PS-SCREENING).

## 7. Responsibility matrix (RACI)

R = responsible (does the work), A = accountable (one per activity),
C = consulted, I = informed.

| Activity | CEO | Client services | Forensics | Processing | Hosting | General counsel | CISO | CTO and platform |
|---|---|---|---|---|---|---|---|---|
| Open a matter and clear conflicts | I | R | I | I | I | A | C | I |
| Collect evidence with chain of custody | - | C | A, R | I | - | C | C | - |
| Process and detect sensitive data | - | I | - | A, R | I | - | C | C |
| Grant a person access to a matter | - | A | - | - | R | C | I | C |
| Produce documents | - | A | - | - | R | C | I | - |
| Place or release a legal hold | I | R | - | - | I | A | I | R |
| Dispose of a matter and certify it | I | C | - | - | C | A | C | R |
| Change the platform | I | - | - | - | I | - | C | A, R |
| Respond to an incident and notify | I | C | C | C | C | R | A, R | R |
| Accept a risk | A | - | - | - | - | C | R | C |
| Review access every quarter | I | C | - | - | C | - | A, R | C |
| Review suppliers every year | A | - | - | - | - | C | R | C |

## 8. Related controls

{{control:PM-2}}

{{control:PM-29}}

{{control:PS-2}}

{{control:AC-5}}
