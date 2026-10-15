# Risk register (RISK-REGISTER; method: RISK-METHOD; owner's decisions
# 2026-10-15: 5x5 likelihood x impact, LOW appetite). Rendered into
# compliance/documents/risk-register.md by Build-ComplianceSite.ps1
# ({{risk-register}}) and checked on every PR by Test-Compliance.ps1:
#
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
# A risk changes in the same PR as the change that affects it; the whole
# register is re-assessed every year and on every significant change.
@{
    Assessed = '2026-10-15'
    Risks    = @(
        @{
            Id = 'R-01'; Title = 'Takeover of the owner''s account'
            Asset = 'The owner''s ETSU identity (Azure Owner, tier-0 runs)'
            Threat = 'Phishing, token theft or a compromised PC gives an attacker the owner''s session and, through it, every resource and the pipeline.'
            Likelihood = 3; Impact = 5; Treatment = 'Modify'
            Measures = 'ETSU multi-factor authentication with number matching; data access only through PIM activation with MFA and a reason (4 hours); every role change emails the owner; Owner kept only as break-glass; nothing changes outside reviewed PRs.'
            ResidualLikelihood = 2; ResidualImpact = 5
            Controls = @('IA-2', 'AC-2', 'AC-6'); Gaps = @('GAP-IA-MFA-SESSION', 'GAP-AC-STANDING-OWNER')
        }
        @{
            Id = 'R-02'; Title = 'A harmful change merged by the single operator'
            Asset = 'All infrastructure (Terraform on main)'
            Threat = 'A mistaken or malicious pull request is approved and applied by the same person who wrote it.'
            Likelihood = 3; Impact = 4; Treatment = 'Modify'
            Measures = 'Every change is a PR with an automated dry run, Checkov scan and recorded approval per production gate; deny guardrails G1-G8 refuse insecure settings whoever applies them; delete locks; nightly drift detection; immutable git and pipeline history.'
            ResidualLikelihood = 2; ResidualImpact = 4
            Controls = @('AC-5', 'CM-3', 'CM-6', 'SA-11'); Gaps = @('GAP-AC-SOD')
        }
        @{
            Id = 'R-03'; Title = 'A change made outside the pipeline'
            Asset = 'All infrastructure'
            Threat = 'Someone with Azure rights changes a resource in the portal or CLI, so Azure no longer matches the reviewed code.'
            Likelihood = 3; Impact = 3; Treatment = 'Modify'
            Measures = 'Nightly drift detection plans every root and fails, naming the resource, on any difference; failed runs email the owner; security-relevant changes alert within minutes; the owner''s rule is PRs only.'
            ResidualLikelihood = 2; ResidualImpact = 2
            Controls = @('CM-5', 'CM-3', 'CA-7'); Gaps = @('GAP-CM-PORTAL')
        }
        @{
            Id = 'R-04'; Title = 'Compromise of the pipeline or its supply chain'
            Asset = 'Pipeline identities, agent image, Terraform providers'
            Threat = 'A malicious provider version, agent image or pipeline change runs with the pipeline''s rights.'
            Likelihood = 2; Impact = 5; Treatment = 'Modify'
            Measures = 'Provider versions pinned with lock-file hashes; agent image built from a pinned toolchain and approved by version; pipeline identities can''t grant roles, create identities or touch tier-0 state; tier 0 runs only as the owner on the PC; access checks prove the limits on every run.'
            ResidualLikelihood = 1; ResidualImpact = 5
            Controls = @('AC-6', 'SR-3', 'SA-10', 'CM-2'); Gaps = @()
        }
        @{
            Id = 'R-05'; Title = 'Production secrets exposed through a pull-request dry run'
            Asset = 'Production secrets (Library vg-iaclab-prod-secrets, Key Vaults)'
            Threat = 'A pull request changes the pipeline to print the prod secret values its dry run receives.'
            Likelihood = 2; Impact = 4; Treatment = 'Modify'
            Measures = 'The pipeline file is generated and reviewed in every PR; Azure DevOps masks secret values in logs; every dry-run log is scanned for leaks; no secret is stored in state (write-only values).'
            ResidualLikelihood = 2; ResidualImpact = 4
            Controls = @('SC-12', 'IA-5'); Gaps = @('GAP-SC-PR-SECRETS')
        }
        @{
            Id = 'R-06'; Title = 'Regional outage'
            Asset = 'Production service, pipeline, state'
            Threat = 'An Azure region (West US) is unavailable for hours or days.'
            Likelihood = 2; Impact = 4; Treatment = 'Modify'
            Measures = 'State replicated to three regions; a Managed DevOps Pool per region; production restorable in Canada Central by geo-restore behind a DNS alias, with drills by PR; every storage account geo-redundant.'
            ResidualLikelihood = 2; ResidualImpact = 2
            Controls = @('CP-2', 'CP-4', 'CP-6', 'CP-7', 'CP-10'); Gaps = @()
        }
        @{
            Id = 'R-07'; Title = 'Loss or corruption of production data'
            Asset = 'Production database'
            Threat = 'A bad change, deletion or corruption destroys or damages the data.'
            Likelihood = 2; Impact = 5; Treatment = 'Modify'
            Measures = 'Point-in-time restore plus long-term backups (weekly 4 weeks, monthly 12 months), geo-redundant; drills prove the restore; a change that destroys the database shows in the dry run and needs approval.'
            ResidualLikelihood = 1; ResidualImpact = 4
            Controls = @('CP-9', 'CP-10', 'CP-4'); Gaps = @()
        }
        @{
            Id = 'R-08'; Title = 'Loss or tampering of Terraform state'
            Asset = 'State storage (three accounts)'
            Threat = 'State is deleted, overwritten or altered, so Terraform loses track of or mis-changes resources.'
            Likelihood = 2; Impact = 5; Treatment = 'Modify'
            Measures = 'Versioning and soft delete; replication to the other two regions; CanNotDelete locks; identity-only access, with tier-0 state refused to the pipeline by an attribute-based condition; firewalls Deny; every write logged.'
            ResidualLikelihood = 1; ResidualImpact = 4
            Controls = @('CP-9', 'AC-3', 'AU-12', 'SC-28'); Gaps = @()
        }
        @{
            Id = 'R-09'; Title = 'Audit logs altered or purged'
            Asset = 'Log Analytics workspaces, evidence snapshots'
            Threat = 'An attacker or an Owner deletes or purges logs to hide activity.'
            Likelihood = 2; Impact = 4; Treatment = 'Retain'
            Measures = 'Evidence snapshots are immutable for 365 days in two regions; logs kept 365 days; workspace deletions and purges reach the Activity Log and the security-change alert.'
            ResidualLikelihood = 2; ResidualImpact = 4
            Controls = @('AU-9', 'AU-11'); Gaps = @('GAP-AU-IMMUTABLE')
        }
        @{
            Id = 'R-10'; Title = 'An attack on the data services goes unnoticed'
            Asset = 'SQL databases, Key Vaults, storage'
            Threat = 'SQL injection, anomalous access or data exfiltration is not detected.'
            Likelihood = 3; Impact = 4; Treatment = 'Retain'
            Measures = 'Audit logs from every data service; alerts on failed SQL logins, denied secret access, refused state or evidence requests and policy denials; Entra-only sign-in; firewalls.'
            ResidualLikelihood = 3; ResidualImpact = 3
            Controls = @('SI-4', 'AU-6', 'RA-5'); Gaps = @('GAP-SI-THREAT-DETECTION', 'GAP-RA-SQL-VA')
        }
        @{
            Id = 'R-11'; Title = 'An exploitable weakness not found by testing'
            Asset = 'Public endpoints'
            Threat = 'A vulnerability exists that only an external scan or penetration test would find.'
            Likelihood = 2; Impact = 4; Treatment = 'Retain'
            Measures = 'Checkov on every PR; Azure Policy (ten frameworks plus the Microsoft cloud security benchmark) at 100% compliant or exempt, with an hourly alert on regressions; patch cadence per PROC-VULN; no application exposed yet.'
            ResidualLikelihood = 2; ResidualImpact = 4
            Controls = @('RA-5', 'SI-2', 'CA-7'); Gaps = @('GAP-RA-ASV', 'GAP-RA-PENTEST')
        }
        @{
            Id = 'R-12'; Title = 'Data services reachable from the internet'
            Asset = 'SQL servers, Key Vaults'
            Threat = 'Public endpoints (protected by firewalls, not private endpoints) are attacked.'
            Likelihood = 2; Impact = 4; Treatment = 'Modify'
            Measures = 'Firewalls admit only the agent subnets, the app subnet and the owner''s address; Entra-only authentication; TLS 1.2; failed logins alert.'
            ResidualLikelihood = 2; ResidualImpact = 3
            Controls = @('SC-7', 'SC-8'); Gaps = @('GAP-SC-SQL-PUBLIC', 'GAP-SC-KV-PUBLIC')
        }
        @{
            Id = 'R-13'; Title = 'Privileged access held outside the project'
            Asset = 'Subscription'
            Threat = 'Tenant administrators with root User Access Administrator (ETSU) could grant themselves any access here.'
            Likelihood = 2; Impact = 5; Treatment = 'Retain'
            Measures = 'Every role-assignment change emails the owner; quarterly access review re-checks the root assignments; exception accepted 2026-10-07.'
            ResidualLikelihood = 2; ResidualImpact = 4
            Controls = @('AC-2', 'AC-6'); Gaps = @('GAP-AC-ROOT-ACCESS')
        }
        @{
            Id = 'R-14'; Title = 'Loss of keys or secrets'
            Asset = 'Key Vaults'
            Threat = 'A vault or its secrets are deleted or purged.'
            Likelihood = 1; Impact = 4; Treatment = 'Modify'
            Measures = 'Soft delete on every vault; purge protection on prod and prod DR; secrets re-creatable from the Library by PR; the same secrets in both production regions.'
            ResidualLikelihood = 1; ResidualImpact = 3
            Controls = @('SC-12', 'CP-9'); Gaps = @('GAP-SC-KV-PURGE', 'GAP-SC-CMK')
        }
        @{
            Id = 'R-15'; Title = 'A breach of regulated data handled without a plan'
            Asset = 'Education, health and card data (none loaded yet)'
            Threat = 'An incident affecting regulated data is mishandled: late or missing notifications, untrained or unscreened staff.'
            Likelihood = 2; Impact = 5; Treatment = 'Modify'
            Measures = 'No real regulated data is loaded until the incident response plan, privacy documents, role training and screening are in place (phases C5b-C5c).'
            ResidualLikelihood = 1; ResidualImpact = 5
            Controls = @('IR-4', 'IR-6', 'PT-2', 'AT-2', 'PS-3'); Gaps = @('GAP-IR-PLAN', 'GAP-IR-NOTIFY', 'GAP-PT-PRIVACY', 'GAP-AT-TRAINING', 'GAP-PS-SCREENING')
        }
        @{
            Id = 'R-16'; Title = 'Spending beyond the budget'
            Asset = 'The subscription''s $100 monthly budget'
            Threat = 'A change, a runaway log volume or an attack runs up costs and forces services off.'
            Likelihood = 2; Impact = 3; Treatment = 'Modify'
            Measures = 'Monthly budget with alerts; daily ingestion caps per workspace with an alert; every cost-bearing change priced in its PR; the free SQL offer pauses when idle.'
            ResidualLikelihood = 1; ResidualImpact = 3
            Controls = @('AU-5', 'CM-3'); Gaps = @()
        }
        @{
            Id = 'R-17'; Title = 'The only operator is unavailable'
            Asset = 'Operations and recovery'
            Threat = 'Illness or absence leaves nobody able to approve, recover or respond.'
            Likelihood = 3; Impact = 3; Treatment = 'Retain'
            Measures = 'Everything is code with runbooks (setup, break-glass, disaster recovery); the platform keeps running unattended; nightly drift and alerts keep watching.'
            ResidualLikelihood = 3; ResidualImpact = 3
            Controls = @('CP-2', 'AC-5'); Gaps = @('GAP-AC-SOD')
        }
        @{
            Id = 'R-18'; Title = 'A supplier changes or withdraws its service'
            Asset = 'Azure for Students offer, ETSU tenant, Azure DevOps'
            Threat = 'The student offer ends, ETSU changes tenant policy, or a Microsoft service changes terms or behaviour.'
            Likelihood = 3; Impact = 4; Treatment = 'Modify'
            Measures = 'Everything is code and can be rebuilt in another subscription; costs are known per resource; the supplier register lists each dependency.'
            ResidualLikelihood = 3; ResidualImpact = 3
            Controls = @('SA-9', 'SR-3'); Gaps = @('GAP-SA-SUPPLIER-REVIEW')
        }
    )
}
