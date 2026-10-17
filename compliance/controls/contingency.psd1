# Contingency planning (CP). Not part of NIST SP 800-171 (which leaves
# contingency planning out), hence no 800-171 mappings here.
@{
    Controls = @(
        @{
            Id             = 'CP-2'
            Title          = 'Contingency plan'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'A written disaster recovery runbook covers failover, planned failback and unplanned failback, each as a pull request flipping a switch; the break-glass runbook covers outages of each region, of the state region and of Azure DevOps. Any single region can be down without blocking changes or recovery.'
            Evidence       = @('doc:PLAN-BCDR', 'doc:REF-DR-RUNBOOK', 'doc:REF-BREAK-GLASS')
        }
        @{
            Id             = 'CP-2(8)'
            Title          = 'Contingency plan | Identify critical assets'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'The business impact analysis lists the critical assets behind each Tier 1 process - identity, the pipeline and its pools, Terraform state, the production database, the key vaults, matter storage, the log workspaces and evidence storage - with their protection and recovery path (REC-BIA, section 5); the contingency plan recovers them in the analysiss order.'
            Evidence       = @('doc:REC-BIA', 'doc:PLAN-BCDR')
        }
        @{
            Id             = 'CP-4'
            Title          = 'Contingency plan testing'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Full disaster recovery drill on 2026-09-27/28 (PRs #34 to #37): geo-restore West US to Canada Central (47m46s), geo-restore Canada Central to West US from Canada East backups (4m36s), database copy back to West US (2m56s); every step verified by an automatic Entra ID login check. Results are recorded in the runbook.'
            Evidence       = @('doc:REF-DR-RUNBOOK', 'pr:34', 'pr:35', 'pr:36', 'pr:37', 'build:69', 'build:71', 'build:73')
        }
        @{
            Id             = 'CP-6'
            Title          = 'Alternate storage site'
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'Prod database backups are geo-redundant (Microsoft-managed copies in East US); the disaster recovery copy''s backups are geo-redundant to Canada East; Terraform state follows its failure domain: each chain''s state lives in its own region and every state container is copied to the other two regions by the pipeline after every apply and checked nightly against its home by hash (ADR-0013, 2026-10-17; object replication before), so no single-region outage blocks deployments to regions that are up (roadmap R1).'
            Evidence       = @('repo:terraform/modules/database/main.tf', 'repo:terraform/shared/state/main.tf', 'doc:PLAN-BCDR', 'repo:docs/adr/0013-state-replicas-copied-by-the-pipeline.md', 'repo:scripts/generate-pipeline.py')
        }
        @{
            Id             = 'CP-7'
            Title          = 'Alternate processing site'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'A pre-staged copy of prod in Canada Central (network, NSGs, Key Vault, monitoring, SQL server) costs nothing while idle and receives the database by geo-restore on demand; prod''s fixed database address (DNS alias) moves to it in a failover. Application secrets are declared once (terraform/environments/prod-secrets.json), entered once in Azure DevOps (no Azure region) and written by the pipeline to both the West US and Canada Central vaults, so the alternate site resumes with no secret missing (roadmap R2, owner''s requirement 2026-10-04). The alternate site cannot fall behind: every pull request''s Validate stage runs scripts/check-dr-parity.py, which fails if prod and prod-dr differ in provider settings, modules, module arguments, variables or outputs, apart from a reviewed list of intended differences (region, network ranges, database restore wiring, DR switches).'
            Evidence       = @('repo:terraform/environments/prod-dr/main.tf', 'repo:terraform/shared/sqlalias/main.tf', 'repo:terraform/environments/prod-secrets.json', 'repo:scripts/generate-pipeline.py', 'repo:scripts/check-dr-parity.py', 'doc:REF-DR-RUNBOOK')
        }
        @{
            Id             = 'CP-9'
            Title          = 'System backup'
            Status         = 'Partially implemented'
            Responsibility = 'Shared'
            Implementation = 'Azure SQL automated backups (full, differential, log) with 7-day point-in-time restore; prod geo-redundant; prod long-term backups (owner, 2026-10-07): each week''s full backup kept 4 weeks and the first of each month kept 12 months, also in prod DR while it serves as prod (a failover) - never for a drill copy; time-based immutability on prod''s long-term backups (2026-10-16), set through the Azure API because azurerm 4.81 does not send its own setting - Unlocked first, which marks backups but does not yet protect them; state blob versioning, plus a write-once copy of each production and shared root''s state after every apply (365 days, 2026-10-16); infrastructure itself is reproducible from code.'
            Evidence       = @('repo:terraform/modules/database/main.tf', 'repo:terraform/shared/state/main.tf')
            Gaps           = @(
                @{ Id = 'GAP-CP-IMMUTABLE-BACKUP'; Description = 'Partially remediated 2026-10-16: prod''s long-term backup policy has time-based immutability enabled, Unlocked (Microsoft: backups are not immutable until the policy is locked), and every apply now copies its root''s state into its region''s archive through a create-only role (2026-10-16). Remaining: lock the backup policy and the archives - until then an identity holding Owner (ransomware) could still release the long-term backups and delete the state versions.'; Blocker = 'Planned'; Cost = 'Low (storage for one write-once copy; to be priced)'; RequiredBy = @('ISO27001', 'SOC2', 'HIPAA', 'PCI-DSS', 'NIST-CSF'); Remediation = 'Evaluate write-once protection for the long-term database backups and a write-once copy of state (Azure immutable storage with a locked policy), then implement by PR; re-score risk R-26.' }
            )
        }
        @{
            Id             = 'CP-10'
            Title          = 'System recovery and reconstitution'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Recovery and reconstitution are Terraform switches (dr_mode, point_prod_alias_at_dr_server, failback_drill, copy_from_database_id) applied by the pipeline, with post-apply login and DNS checks; both directions were proven in the 2026-09-28 drill.'
            Evidence       = @('doc:REF-DR-RUNBOOK', 'repo:terraform/scripts/test-sql-login.ps1')
        }
    )
}
