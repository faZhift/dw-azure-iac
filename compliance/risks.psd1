# Risk register (RISK-REGISTER; method: RISK-METHOD; owner's decisions
# 2026-10-15: 5x5 likelihood x impact, LOW appetite). The business is DW
# Security Services, LLC, an eDiscovery provider (fictional; ISMS-SCOPE):
# client data arrives per matter and can hold trade secrets, personal data,
# health records, student records or card numbers. Rendered into
# compliance/documents/risk-register.md by Build-ComplianceSite.ps1
# ({{risk-register}}) and checked on every PR by Test-Compliance.ps1:
#
#   Source     External | Insider | Error | Supplier | Environmental
#   Likelihood, Impact                  1-5 before treatment (inherent)
#   ResidualLikelihood, ResidualImpact  1-5 with today's measures
#   Treatment  Modify (reduce) | Avoid | Share (transfer) | Retain (accept)
#   Controls   catalog control IDs that carry the measures
#   Gaps       catalog gap IDs that keep the residual where it is
#
# Appetite (RISK-METHOD section 4), applied to the RESIDUAL score:
#   1-6    accept and monitor
#   7-14   accept only as a recorded exception: at least one gap (with its
#          blocker, cost and remediation) must be listed - the check fails
#          otherwise
#   15-25  outside appetite: must be treated further - the check fails
#
# "Avoid" here means: no client data is loaded until the platform that
# handles it (stage 07) and its controls exist. Those risks are re-scored
# in the stage 07 pull requests that build the controls.
@{
    Assessed = '2026-10-15'
    Risks    = @(
        # ---- Client data (the business) -----------------------------------
        @{
            Id = 'R-01'; Source = 'Error'; Title = 'One client''s data exposed to another client or matter'
            Asset = 'Matter data (review platform, stage 07)'
            Threat = 'A permission mistake, shared storage or a query without a matter filter lets reviewers of one matter see another matter''s documents - a breach of protective orders and client contracts.'
            Likelihood = 3; Impact = 5; Treatment = 'Avoid'
            Measures = 'No client data is loaded yet. Built and tested (stage 07, ADR-0014): a storage container and a customer-managed key per matter (PRs 150, 157); the ethical wall enforced on the server before any storage call, a denied attempt logged (404, wall.denied); a test tries every persona against every matter on every build and fails it on any leak (PR 159); every view an audit event in an append-only ledger table. Intake verification is outside the first version''s scope (tabletop 2026-10-15, F5).'
            ResidualLikelihood = 1; ResidualImpact = 5
            Controls = @('AC-3', 'AC-6', 'PL-8'); Gaps = @()
        }
        @{
            Id = 'R-02'; Source = 'Error'; Title = 'Evidence integrity cannot be proven (chain of custody)'
            Asset = 'Collected evidence and productions'
            Threat = 'Evidence is altered, or its handling can''t be shown, so a court may exclude it or sanction the client for spoliation.'
            Likelihood = 2; Impact = 5; Treatment = 'Avoid'
            Measures = 'No client data is loaded yet. Built: every document is checked against its SHA-256 from the repository''s manifest when loaded and on every read, and each production lists the SHA-256 of every file; Azure refuses any overwrite in a held matter (proven on every deploy); coding, productions and audit events are kept in append-only ledger tables. Not built: hashing at intake against a collection manifest (outside the first version''s scope). The evidence store proves the write-once pattern (snapshots, 365 days).'
            ResidualLikelihood = 1; ResidualImpact = 5
            Controls = @('AU-9', 'AU-12', 'SC-28'); Gaps = @()
        }
        @{
            Id = 'R-03'; Source = 'Error'; Title = 'A legal hold fails, or data is kept past disposition'
            Asset = 'Matter data under hold; closed matters'
            Threat = 'Data under a legal hold is deleted (spoliation), or a closed matter''s data is kept after the contract requires its certified destruction.'
            Likelihood = 2; Impact = 5; Treatment = 'Avoid'
            Measures = 'No client data is loaded yet. Built and proven (stage 07, ADR-0014): container legal holds placed and released only by PR and enforced by Azure against everyone (PRs 150-153; all six prod matters held, PR 157), checked nightly against the matter register until 2026-10-29 (GAP-CA-NIGHTLY); a held matter can''t be disposed (Terraform validation and the register guard); disposition by PR behind the owner''s manual verification, with crypto-shredding, proven on the dev canary (PR 154) and recorded in a two-part destruction certificate (REG-DISPOSITION).'
            ResidualLikelihood = 1; ResidualImpact = 5
            Controls = @('SI-12', 'CP-9'); Gaps = @()
        }
        @{
            Id = 'R-04'; Source = 'Error'; Title = 'Privileged or protected data produced by mistake'
            Asset = 'Productions'
            Threat = 'A production includes privileged documents, or unredacted personal, health or card data, and is delivered to opposing counsel.'
            Likelihood = 3; Impact = 4; Treatment = 'Avoid'
            Measures = 'No client data is loaded yet. Built (PR 166): privileged documents are withheld and listed in a privilege log, never produced; card numbers are redacted to their last four digits in review and in productions; a production needs the client''s attorney''s approval of its exact manifest; delivery by expiring link with a separate access code. Not built: automated sensitive-data detection (labels come from the synthetic matters'' metadata).'
            ResidualLikelihood = 1; ResidualImpact = 4
            Controls = @('AC-3', 'SC-8'); Gaps = @()
        }
        @{
            Id = 'R-05'; Source = 'Insider'; Title = 'Misuse by contract reviewers or staff'
            Asset = 'Matter data'
            Threat = 'A reviewer copies or leaks documents, or browses matters they don''t work on.'
            Likelihood = 3; Impact = 4; Treatment = 'Avoid'
            Measures = 'No client data is loaded yet. Built: per-matter access (the ethical wall, tested on every build); review without downloads; reviewers can''t produce (SOD-06). Before client data: a conflicts check before assignment (simulated today), access removed at matter close, export granted per matter (tabletop 2026-10-15, F6 and F8); screening and role training.'
            ResidualLikelihood = 1; ResidualImpact = 4
            Controls = @('AC-2', 'AC-6', 'PS-3', 'AT-2'); Gaps = @('GAP-PS-SCREENING')
        }
        @{
            Id = 'R-06'; Source = 'External'; Title = 'A client data breach handled without a plan'
            Asset = 'All client data'
            Threat = 'An incident is mishandled: the covered entity (HIPAA business associate agreement), the school (FERPA), clients and regulators are told late or not at all.'
            Likelihood = 2; Impact = 5; Treatment = 'Avoid'
            Measures = 'Incident response plan with eDiscovery playbooks and notification duties approved and exercised (tabletop 2026-10-15); privacy policy, processing register and FERPA procedure approved; contact list confirmed current (2026-10-15).'
            ResidualLikelihood = 1; ResidualImpact = 5
            Controls = @('IR-4', 'IR-6', 'PT-2'); Gaps = @()
        }
        @{
            Id = 'R-07'; Source = 'Environmental'; Title = 'Client data stored outside the United States'
            Asset = 'Matter data, backups, logs'
            Threat = 'Disaster-recovery copies in Canada Central breach a US client''s data-residency terms.'
            Likelihood = 5; Impact = 3; Treatment = 'Modify'
            Measures = 'The lab is limited to its subscription''s allowed regions, so Canada Central is the recovery region (owner, 2026-10-15). Client terms state where copies are kept; a US-only client would need US-only primary and recovery regions.'
            ResidualLikelihood = 3; ResidualImpact = 3
            Controls = @('CM-12'); Gaps = @('GAP-CM-RESIDENCY')
        }
        @{
            Id = 'R-08'; Source = 'Environmental'; Title = 'A court deadline missed because of an outage'
            Asset = 'Review and production services'
            Threat = 'A regional outage or failed deployment stops a production due under a court order.'
            Likelihood = 2; Impact = 4; Treatment = 'Modify'
            Measures = 'State copied to three regions after every apply (ADR-0013; checked nightly until 2026-10-29), and a pipeline pool per region; production restorable in Canada Central behind a DNS alias, with drills by PR; every storage account geo-redundant.'
            ResidualLikelihood = 2; ResidualImpact = 2
            Controls = @('CP-2', 'CP-4', 'CP-6', 'CP-7', 'CP-10', 'CP-2(8)', 'RA-9'); Gaps = @()
        }

        # ---- The platform ---------------------------------------------------
        @{
            Id = 'R-09'; Source = 'External'; Title = 'Takeover of the owner''s account'
            Asset = 'The owner''s ETSU identity (Azure Owner, tier-0 runs)'
            Threat = 'Phishing, token theft or a compromised PC gives an attacker the owner''s session and, through it, every resource and the pipeline.'
            Likelihood = 3; Impact = 5; Treatment = 'Modify'
            Measures = 'ETSU multi-factor authentication with number matching; data access only through PIM activation with MFA and a reason (4 hours); every role change emails the owner; Owner kept as break-glass; nothing changes outside reviewed PRs.'
            ResidualLikelihood = 2; ResidualImpact = 5
            Controls = @('IA-2', 'AC-2', 'AC-6'); Gaps = @('GAP-IA-MFA-SESSION', 'GAP-AC-STANDING-OWNER')
        }
        @{
            Id = 'R-10'; Source = 'Insider'; Title = 'A harmful change merged by the single operator'
            Asset = 'All infrastructure (Terraform on main)'
            Threat = 'A mistaken or malicious pull request is approved and applied by the same person who wrote it.'
            Likelihood = 3; Impact = 4; Treatment = 'Modify'
            Measures = 'Every change is a PR with an automated dry run, Checkov scan and recorded approval at each production gate; deny guardrails G1-G10 refuse insecure settings whoever applies them; delete locks; drift detection on every merge (every root nightly until 2026-10-29); immutable git and pipeline history.'
            ResidualLikelihood = 2; ResidualImpact = 4
            Controls = @('AC-5', 'CM-3', 'CM-6', 'SA-11'); Gaps = @('GAP-AC-SOD')
        }
        @{
            Id = 'R-11'; Source = 'Insider'; Title = 'A change made outside the pipeline'
            Asset = 'All infrastructure'
            Threat = 'Someone with Azure rights changes a resource in the portal or CLI, so Azure no longer matches the reviewed code.'
            Likelihood = 3; Impact = 3; Treatment = 'Modify'
            Measures = 'Drift detection: every merge re-plans the roots it touches and fails, naming the resource, on any difference (every root nightly from 2026-10-06 to 2026-10-29; GAP-CA-NIGHTLY); failed runs email the owner; security-relevant changes and policy regressions alert. Changes the pipeline cannot make (Azure DevOps settings, the tenant, the workstation) are recorded the same day in REG-CHANGES-MANUAL and reconciled quarterly against the Azure DevOps audit log (2026-10-17).'
            ResidualLikelihood = 2; ResidualImpact = 2
            Controls = @('CM-5', 'CM-3', 'CA-7'); Gaps = @('GAP-CM-PORTAL', 'GAP-CM-ADO-AS-CODE')
        }
        @{
            Id = 'R-12'; Source = 'Supplier'; Title = 'Compromise of the pipeline or its supply chain'
            Asset = 'Pipeline identities, agent image, Terraform providers'
            Threat = 'A malicious provider version, agent image or pipeline change runs with the pipeline''s rights.'
            Likelihood = 2; Impact = 5; Treatment = 'Modify'
            Measures = 'Provider versions pinned with lock-file hashes; agent image built from a pinned toolchain and approved by version; pipeline identities can''t grant roles, create identities or touch tier-0 state; tier 0 runs only as the owner on the PC; access checks prove the limits on every run.'
            ResidualLikelihood = 1; ResidualImpact = 5
            Controls = @('AC-6', 'SR-3', 'SA-10', 'CM-2'); Gaps = @()
        }
        @{
            Id = 'R-13'; Source = 'Insider'; Title = 'Production secrets exposed through a pull-request dry run'
            Asset = 'Production secrets (Library, Key Vaults)'
            Threat = 'A pull request changes the pipeline to print the prod secret values its dry run receives.'
            Likelihood = 2; Impact = 4; Treatment = 'Modify'
            Measures = 'Since 2026-10-16 dry runs never receive secret values: plans use placeholders (safe because the values are write-only and never in state or the saved plan), the secret variable group is linked only to the production apply stages, and a branch control check on the group admits only runs from main while main''s branch protection is in force - so a pull request that rewrites the pipeline is refused by Azure DevOps itself. Also: Azure DevOps masks secret values in logs and every dry-run log is scanned for leaks.'
            ResidualLikelihood = 1; ResidualImpact = 4
            Controls = @('SC-12', 'IA-5'); Gaps = @()
        }
        @{
            Id = 'R-14'; Source = 'Error'; Title = 'Loss or corruption of production data'
            Asset = 'Production database'
            Threat = 'A bad change, deletion or corruption destroys or damages the data.'
            Likelihood = 2; Impact = 5; Treatment = 'Modify'
            Measures = 'Wind-down W-7 (2026-10-31): the database was deleted on purpose, by reviewed PR, with its long-term backups kept until they expire. As operated until then: point-in-time restore plus long-term backups (weekly 4 weeks, monthly 12 months), geo-redundant; drills prove the restore; a change that destroys the database shows in the dry run and needs approval.'
            ResidualLikelihood = 1; ResidualImpact = 4
            Controls = @('CP-9', 'CP-10', 'CP-4'); Gaps = @()
        }
        @{
            Id = 'R-15'; Source = 'Error'; Title = 'Loss or tampering of Terraform state'
            Asset = 'State storage (three accounts)'
            Threat = 'State is deleted, overwritten or altered, so Terraform loses track of or mis-changes resources.'
            Likelihood = 2; Impact = 5; Treatment = 'Modify'
            Measures = 'Versioning and soft delete; replication to the other two regions; CanNotDelete locks; identity-only access, with tier-0 state refused to the pipeline by an attribute-based condition; firewalls Deny; every write logged.'
            ResidualLikelihood = 1; ResidualImpact = 4
            Controls = @('CP-9', 'AC-3', 'AU-12', 'SC-28'); Gaps = @()
        }
        @{
            Id = 'R-16'; Source = 'Insider'; Title = 'Audit logs altered or purged'
            Asset = 'Log Analytics workspaces, evidence snapshots'
            Threat = 'An attacker or an Owner deletes or purges logs to hide activity - or the logs that would prove chain of custody.'
            Likelihood = 2; Impact = 4; Treatment = 'Retain'
            Measures = 'Evidence snapshots immutable for 365 days in two regions; logs kept 365 days, with a write-once copy of every production and shared log in its region''s archive under a Locked 365-day policy (GAP-AU-IMMUTABLE closed 2026-10-25, PR 2c), which no Owner can shorten or remove; workspace deletions and purges reach the Activity Log and the security-change alert.'
            ResidualLikelihood = 1; ResidualImpact = 4
            Controls = @('AU-9', 'AU-11'); Gaps = @()
        }
        @{
            Id = 'R-17'; Source = 'External'; Title = 'An attack on the data services goes unnoticed'
            Asset = 'SQL databases, Key Vaults, storage'
            Threat = 'SQL injection, anomalous access or bulk exfiltration of matter data is not detected.'
            Likelihood = 3; Impact = 4; Treatment = 'Retain'
            Measures = 'Audit logs from every data service; alerts on failed SQL logins, denied secret access, refused state or evidence requests and policy denials; Entra-only sign-in; firewalls.'
            ResidualLikelihood = 3; ResidualImpact = 3
            Controls = @('SI-4', 'AU-6', 'RA-5'); Gaps = @('GAP-SI-THREAT-DETECTION', 'GAP-RA-SQL-VA')
        }
        @{
            Id = 'R-18'; Source = 'External'; Title = 'An exploitable weakness not found by testing'
            Asset = 'Public endpoints'
            Threat = 'A vulnerability exists that only an external scan or penetration test would find.'
            Likelihood = 2; Impact = 4; Treatment = 'Retain'
            Measures = 'Checkov on every PR; Azure Policy (ten frameworks plus the Microsoft cloud security benchmark) at 100% compliant or exempt, with an hourly alert on regressions; patch cadence per PROC-VULN; no application exposed yet.'
            ResidualLikelihood = 2; ResidualImpact = 4
            Controls = @('RA-5', 'SI-2', 'CA-7'); Gaps = @('GAP-RA-ASV', 'GAP-RA-PENTEST')
        }
        @{
            Id = 'R-19'; Source = 'External'; Title = 'Data services reachable from the internet'
            Asset = 'SQL servers, Key Vaults'
            Threat = 'Public endpoints (protected by firewalls, not private endpoints) are attacked.'
            Likelihood = 2; Impact = 4; Treatment = 'Modify'
            Measures = 'Firewalls admit only the agent subnets, the app subnet and the owner''s address; Entra-only authentication; TLS 1.2; failed logins alert.'
            ResidualLikelihood = 2; ResidualImpact = 3
            Controls = @('SC-7', 'SC-8'); Gaps = @('GAP-SC-SQL-PUBLIC', 'GAP-SC-KV-PUBLIC')
        }
        @{
            Id = 'R-20'; Source = 'Supplier'; Title = 'Privileged access held outside the company'
            Asset = 'Subscription'
            Threat = 'Tenant administrators with root User Access Administrator (ETSU) could grant themselves access to client data.'
            Likelihood = 3; Impact = 5; Treatment = 'Retain'
            Measures = 'Happened 2026-10-21 (IR-2026-001): an ETSU administrator granted itself Owner by PIM and changed the prod SQL server''s admin and firewall; only synthetic data was read. The owner did not report it, assuming routine audits. Since then the security alert also covers PIM eligibility and activation requests and SQL admin and firewall writes, and a nightly job failed on any SQL firewall rule Terraform did not make (until 2026-10-29; GAP-CA-NIGHTLY). Root assignments re-checked quarterly; exception accepted 2026-10-07.'
            ResidualLikelihood = 3; ResidualImpact = 4
            Controls = @('AC-2', 'AC-6'); Gaps = @('GAP-AC-ROOT-ACCESS')
        }
        @{
            Id = 'R-21'; Source = 'Error'; Title = 'Loss of keys or secrets'
            Asset = 'Key Vaults'
            Threat = 'A vault or its secrets are deleted or purged.'
            Likelihood = 1; Impact = 4; Treatment = 'Modify'
            Measures = 'Soft delete on every vault (guardrail G6), 90-day retention on every vault since PRs 3c and 3d (GAP-SC-KV-PURGE closed 2026-10-25); purge protection on prod and prod DR; secrets re-creatable from the Library by PR; the same secrets in both production regions.'
            ResidualLikelihood = 1; ResidualImpact = 3
            Controls = @('SC-12', 'CP-9'); Gaps = @('GAP-SC-CMK')
        }
        @{
            Id = 'R-22'; Source = 'Error'; Title = 'Spending beyond the budget'
            Asset = 'The $100 Azure for Students credit (one credit for 12 months)'
            Threat = 'A change, a runaway log volume, a large client collection or an attack runs up costs and forces services off.'
            Likelihood = 2; Impact = 3; Treatment = 'Modify'
            Measures = 'Found 2026-10-29: the credit is one $100 for 12 months, not $100 a month, and $61.53 was spent by 2026-10-28 at about $2.20 a day; treated by the wind-down (ADR-0016) to about $1 a month, the showcase kept. A budget for the whole credit (budget-iaclab-subscription, 70/80/90/95%) and a $5 monthly tripwire (budget-iaclab-monthly); daily ingestion caps per workspace with an alert; every cost-bearing change priced in its PR; the free SQL offer pauses when idle.'
            ResidualLikelihood = 1; ResidualImpact = 3
            Controls = @('AU-5', 'CM-3'); Gaps = @()
        }
        @{
            Id = 'R-23'; Source = 'Environmental'; Title = 'The only operator is unavailable'
            Asset = 'Operations, recovery and client deadlines'
            Threat = 'Illness or absence leaves nobody able to approve, recover or respond during a matter.'
            Likelihood = 3; Impact = 3; Treatment = 'Retain'
            Measures = 'Everything is code with runbooks (setup, break-glass, disaster recovery); the platform keeps running unattended; the alerts and Azure Policy keep watching (nightly drift ended 2026-10-29 for the wind-down, ADR-0016).'
            ResidualLikelihood = 3; ResidualImpact = 3
            Controls = @('CP-2', 'AC-5'); Gaps = @('GAP-AC-SOD')
        }
        @{
            Id = 'R-24'; Source = 'Supplier'; Title = 'A supplier changes or withdraws its service'
            Asset = 'Azure for Students offer, ETSU tenant, Azure DevOps'
            Threat = 'The student offer ends, ETSU changes tenant policy, or a Microsoft service changes terms or behaviour.'
            Likelihood = 3; Impact = 4; Treatment = 'Modify'
            Measures = 'Everything is code and can be rebuilt in another subscription; costs are known per resource; the supplier register lists each dependency.'
            ResidualLikelihood = 3; ResidualImpact = 3
            Controls = @('SA-9', 'SR-3'); Gaps = @('GAP-SA-SUPPLIER-REVIEW')
        }
        # ---- External attackers (added 2026-10-15, C5b) ----------------------
        @{
            Id = 'R-25'; Source = 'External'; Title = 'An outside attacker breaks into the review platform'
            Asset = 'Matter data (review platform, stage 07)'
            Threat = 'Web attacks (injection, broken access control) or stolen reviewer and client credentials - phishing, password reuse - give an attacker access to matter documents.'
            Likelihood = 4; Impact = 5; Treatment = 'Avoid'
            Measures = 'No client data is loaded yet. Built: per-matter authorization checked on the server on every request and tested on every build; the app holds no secret (identities only); a Content Security Policy that allows no inline code; HTTPS only (guardrail G10) and TLS 1.2; only the owner''s address and the agents reach the app. Not possible in this tenant: Microsoft Entra sign-in with MFA for reviewers and client users needs an app registration, which the tenant forbids (personas instead; exemption org-app-registrations) - required before any real client data, as is security testing (GAP-RA-PENTEST).'
            ResidualLikelihood = 1; ResidualImpact = 5
            Controls = @('AC-3', 'IA-2', 'SC-7', 'RA-5'); Gaps = @('GAP-RA-PENTEST')
        }
        @{
            Id = 'R-26'; Source = 'External'; Title = 'Ransomware or a destructive attack'
            Asset = 'Production data, backups, state, evidence'
            Threat = 'An attacker with administrative access encrypts or deletes data and its backups, then demands payment.'
            Likelihood = 3; Impact = 5; Treatment = 'Modify'
            Measures = 'No servers or file shares to encrypt; everything rebuilds from code; state versioned and copied to three regions under delete locks; evidence snapshots immutable for 365 days; database backups managed by Microsoft (point-in-time and long-term, geo-redundant), the long-term ones immutable under a Locked policy, and a write-once state copy after every apply (GAP-CP-IMMUTABLE-BACKUP closed 2026-10-25, PR 2c); deletions alert the owner.'
            ResidualLikelihood = 1; ResidualImpact = 4
            Controls = @('CP-9', 'CP-10', 'AU-9'); Gaps = @()
        }
        @{
            Id = 'R-27'; Source = 'External'; Title = 'Malware hidden in collected client data'
            Asset = 'Processing platform (stage 07)'
            Threat = 'A collection contains malicious files that run or spread during processing or when a reviewer opens a document.'
            Likelihood = 3; Impact = 4; Treatment = 'Avoid'
            Measures = 'No client data is loaded yet. Built: documents are shown as escaped text, never opened natively or downloaded. Not built (outside the first version''s scope): processing in isolated, short-lived compute with no outbound internet, and malware scanning at intake - both required before any real client data.'
            ResidualLikelihood = 1; ResidualImpact = 4
            Controls = @('SC-7', 'SI-4'); Gaps = @()
        }
        @{
            Id = 'R-28'; Source = 'External'; Title = 'A production sent to the wrong party'
            Asset = 'Productions'
            Threat = 'A social-engineering request or an addressing mistake delivers a production to someone not entitled to it.'
            Likelihood = 2; Impact = 4; Treatment = 'Avoid'
            Measures = 'No client data is loaded yet. Built (PR 166): a production only after the client''s attorney approves its exact manifest; delivery by an expiring link with a separate access code; every download recorded with its file''s hash in an append-only ledger table. Not built: a register of each matter''s recipients checked automatically - the recipient check is a manual step (simulated).'
            ResidualLikelihood = 1; ResidualImpact = 4
            Controls = @('AC-3', 'AU-12'); Gaps = @()
        }
        @{
            Id = 'R-29'; Source = 'External'; Title = 'Denial of service before a court deadline'
            Asset = 'Review and production services'
            Threat = 'A flood of traffic makes the platform unreachable when a production is due.'
            Likelihood = 2; Impact = 3; Treatment = 'Retain'
            Measures = 'Azure''s built-in network protection for every public endpoint; productions can be delivered from the recovery region; Network Protection (about $2,900/month) is waived for budget (exemption budget-network).'
            ResidualLikelihood = 2; ResidualImpact = 3
            Controls = @('SC-7', 'CP-7'); Gaps = @()
        }
        # ---- The showcase (design approved 2026-10-25, ADR-0015) -----------
        # Public since PR S-5 (2026-10-29); each risk was re-scored in the
        # pull request that built its measures.
        @{
            Id = 'R-30'; Source = 'External'; Title = 'Public abuse of the showcase, or its cost'
            Asset = 'The production review app and its logs (showcase)'
            Threat = 'Once the app is public, bots, scrapers or a deliberate flood exhaust its single instance (B1 until wind-down W-5; on F1 since, a flood can also use up the Free tier''s daily CPU or outbound-data quota, which stops the site with 403 until midnight UTC) or fill the workspace''s 1.5 GB daily log cap, so the site is slow or down when an employer opens it and request logs stop for the rest of the day.'
            Likelihood = 3; Impact = 3; Treatment = 'Modify'
            Measures = 'Public since S-5 (2026-10-29). Built (S-3a): per-address rate limits of 120 requests and 40 POSTs a minute (sized at 2.5 times the pipeline''s busiest minute), keyed by the address App Service''s front end appends, never one the client sends; 4 KB form bodies; no uploads; noindex and a robots.txt that disallows everything but LinkedIn''s link-preview crawler (2026-11-22); one instance with no autoscale bounds compute cost (B1, fixed price; F1, free, since W-5 - its quotas were about 40 times the busiest day of the week before: 89 CPU seconds and 4.4 MB out); the daily-cap alert, and every log also copied to the write-once archive, which has no cap. S-5: alert-iaclab-review-requests-prod-wus emails the owner above 1,000 requests in 15 minutes (the 14-day peak before opening was 84), and closing the door is one line in a pull request (docs/operations.md). No web application firewall (GAP-SC-WAF, budget).'
            ResidualLikelihood = 2; ResidualImpact = 3
            Controls = @('SC-5', 'SC-7', 'AU-12', 'SI-4'); Gaps = @('GAP-SC-WAF')
        }
        @{
            Id = 'R-31'; Source = 'Error'; Title = 'Information disclosure through the public site'
            Asset = 'Compliance records and design documents (showcase)'
            Threat = 'A published page carries what must stay private: a real person''s or organization''s name, an Azure tenant, subscription or object ID, an IP address, a shared access signature, licensed framework text, or a secret - a privacy or licence breach, or a map for an attacker.'
            Likelihood = 3; Impact = 3; Treatment = 'Modify'
            Measures = 'Public since S-5 (2026-10-29). Built (S-2): a public edition built from each reviewed commit by the pipeline only, through a reviewed publication filter (people and organizations as roles, no IDs or addresses, files omitted, licensed text as IDs only) with a fail-closed leak check on every pull request and deploy that also tests the Library secrets'' exact values, its rules proven by planted examples; the private edition stays the audit record. Resource names and address ranges are public by design: no data path accepts anything but an identity, behind firewalls that deny by default.'
            ResidualLikelihood = 1; ResidualImpact = 3
            Controls = @('AC-22', 'CM-3', 'SC-28'); Gaps = @()
        }
        @{
            Id = 'R-32'; Source = 'External'; Title = 'Confusion with a real company of a similar name'
            Asset = 'The owner''s reputation; third parties of a similar name'
            Threat = 'A real security company named "DW Security" (in Canada and the UK) or its customers mistake the fictional DW Security Services for it, or someone takes the showcase for a real provider holding real client data.'
            Likelihood = 2; Impact = 3; Treatment = 'Modify'
            Measures = 'Public since S-5 (2026-10-29). Every page says the company is fictional and not affiliated with any real company of a similar name, and that every document is synthetic; the site is kept out of search engines (noindex, robots.txt; only LinkedIn''s crawler may read a page, for a shared link''s preview card, since 2026-11-22) and shared by link; no custom domain that looks like a company''s.'
            ResidualLikelihood = 1; ResidualImpact = 3
            Controls = @('AC-22', 'PL-4'); Gaps = @()
        }
        @{
            Id = 'R-33'; Source = 'External'; Title = 'Visitor content stored or shown to others'
            Asset = 'The review ledger and matter containers (showcase)'
            Threat = 'A visitor types offensive, unlawful or malicious content into a coding note or a production, and it is stored for good in an append-only ledger or a held container, or shown to the next visitor.'
            Likelihood = 4; Impact = 3; Treatment = 'Avoid'
            Measures = 'Public since S-5 (2026-10-29). Built (S-3a) and tested: every session - the owner''s included - is a sandbox: coding decisions and productions stay in that session''s memory, are shown only to it, and are discarded at sign-out, expiry or a restart (a test proves another visitor and the real store never see them); the real ledger records only metadata, marked sandbox (action, persona, document ID - never a note); notes at most 500 characters; 2 MB a sandbox and 48 MB in all; no uploads; output is HTML-escaped under a Content Security Policy that allows no inline code.'
            ResidualLikelihood = 1; ResidualImpact = 2
            Controls = @('AC-22', 'AU-9', 'AC-3'); Gaps = @()
        }
        # ---- Stage 07 (design approved 2026-10-17, ADR-0014) ---------------
        @{
            Id = 'R-34'; Source = 'External'; Title = 'A production link forwarded or leaked'
            Asset = 'Productions (review platform, stage 07)'
            Threat = 'The expiring link sent to the receiving party is forwarded, posted or intercepted, and someone outside the case downloads the production.'
            Likelihood = 3; Impact = 4; Treatment = 'Avoid'
            Measures = 'No client data is loaded yet. Built in PR 07-8d2: a link reaches one production only, after the client''s approval; the link carries only its ID, and a separate 256-bit access code (shown once, stored as its hash, never in a URL or log) must be typed in, so a forwarded link alone opens nothing; 7 days by default, 14 at most; revocable (410 Gone); a receiving session lasts an hour at most; every download recorded with file hash and address in an append-only ledger table - the address App Service''s front end appended, not one the client sent (the first X-Forwarded-For entry was recorded until PR 07-10b; found in the showcase pre-flight, 2026-10-26); HTTPS only.'
            ResidualLikelihood = 1; ResidualImpact = 4
            Controls = @('AC-3', 'AU-12', 'SC-8'); Gaps = @()
        }
        @{
            Id = 'R-35'; Source = 'Error'; Title = 'A matter key lost or deleted by mistake'
            Asset = 'Matter data encrypted with its own key (stage 07)'
            Threat = 'A matter''s customer-managed key is deleted, disabled or unreachable before the matter closes, making its documents unreadable - in effect destroying them while they must be kept.'
            Likelihood = 2; Impact = 5; Treatment = 'Avoid'
            Measures = 'No client data is loaded yet. Built (ADR-0014): keys only in keys-only vaults with purge protection and 90-day retention from creation (PR 146); deleted only by a disposition PR behind the manual verification gate (proven on the dev canary, PR 154); a held matter can''t be disposed (Terraform validation); a deleted key stays recoverable for 90 days; Key Vault replicates itself to the paired region.'
            ResidualLikelihood = 1; ResidualImpact = 5
            Controls = @('SC-12', 'CP-9'); Gaps = @()
        }
        @{
            Id = 'R-36'; Source = 'Error'; Title = 'Session secrets copied into request logs'
            Asset = 'Review app sessions (stage 07)'
            Threat = 'App Service''s request log records each request''s Cookie header, so a session ID - a bearer secret - is stored with the logs; anyone who can read them could take over a live session. Found 2026-10-21 in the stage 07-8d pre-flight: 28 IDs in prod''s workspace and write-once archive.'
            Likelihood = 2; Impact = 3; Treatment = 'Retain'
            Measures = 'From PR 07-8d1, each workspace''s transformation stores cookie names only. Retained: the write-once archive keeps raw lines (transformations do not reach it), but a session dies within 8 hours (a receiving party''s within 1), SQL keeps only its hash, the app admits only the owner''s PC and the agents, and the logs are readable only by the owner and the pipeline.'
            ResidualLikelihood = 1; ResidualImpact = 2
            Controls = @('AU-9', 'IA-5'); Gaps = @()
        }
    )
}
