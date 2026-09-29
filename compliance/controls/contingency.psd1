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
            Mappings       = @{ 'ISO27001' = @('A.5.29', 'A.5.30'); 'NIST-CSF' = @('ID.IM-04', 'RC.RP-01') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'CP-4'
            Title          = 'Contingency plan testing'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Full disaster recovery drill on 2026-09-27/28 (PRs #34 to #37): geo-restore West US to Canada Central (47m46s), geo-restore Canada Central to West US from Canada East backups (4m36s), database copy back to West US (2m56s); every step verified by an automatic Entra ID login check. Results are recorded in the runbook.'
            Evidence       = @('doc:REF-DR-RUNBOOK', 'pr:34', 'pr:35', 'pr:36', 'pr:37', 'build:69', 'build:71', 'build:73')
            Mappings       = @{ 'ISO27001' = @('A.5.30'); 'NIST-CSF' = @('ID.IM-02', 'RC.RP-01') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'CP-6'
            Title          = 'Alternate storage site'
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'Prod database backups are geo-redundant (Microsoft-managed copies in East US); the disaster recovery copy''s backups are geo-redundant to Canada East; Terraform state is replicated from North Central US to West US and Canada Central.'
            Evidence       = @('repo:terraform/modules/database/main.tf', 'repo:terraform/shared/state/main.tf', 'doc:PLAN-BCDR')
            Mappings       = @{ 'ISO27001' = @('A.8.13', 'A.8.14'); 'NIST-CSF' = @('PR.DS-11', 'PR.IR-03') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'CP-7'
            Title          = 'Alternate processing site'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'A pre-staged copy of prod in Canada Central (network, NSGs, Key Vault, monitoring, SQL server) costs nothing while idle and receives the database by geo-restore on demand; prod''s fixed database address (DNS alias) moves to it in a failover.'
            Evidence       = @('repo:terraform/environments/prod-dr/main.tf', 'repo:terraform/shared/sqlalias/main.tf', 'doc:REF-DR-RUNBOOK')
            Mappings       = @{ 'ISO27001' = @('A.8.14', 'A.5.30'); 'NIST-CSF' = @('PR.IR-03') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'CP-9'
            Title          = 'System backup'
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'Azure SQL automated backups (full, differential, log) with 7-day point-in-time restore; prod geo-redundant; state blob versioning; infrastructure itself is reproducible from code.'
            Evidence       = @('repo:terraform/modules/database/main.tf', 'repo:terraform/shared/state/main.tf')
            Gaps           = @(
                @{ Id = 'GAP-CP-LTR'; Description = 'Point-in-time restore window is 7 days (Basic tier maximum); no long-term backup retention.'; Blocker = 'Budget'; Cost = 'Long-term retention storage, cents to a few dollars/month depending on schedule (estimate to verify); a higher tier for 35-day PITR adds about $10+/month'; RequiredBy = @('HIPAA', 'SOC2'); Remediation = 'Would add weekly/monthly long-term retention backups per the retention standard.' }
            )
            Mappings       = @{ 'ISO27001' = @('A.8.13'); 'NIST-CSF' = @('PR.DS-11') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'CP-10'
            Title          = 'System recovery and reconstitution'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Recovery and reconstitution are Terraform switches (dr_mode, point_prod_alias_at_dr_server, failback_drill, copy_from_database_id) applied by the pipeline, with post-apply login and DNS checks; both directions were proven in the 2026-09-28 drill.'
            Evidence       = @('doc:REF-DR-RUNBOOK', 'repo:terraform/scripts/test-sql-login.ps1')
            Mappings       = @{ 'ISO27001' = @('A.5.30', 'A.8.14'); 'NIST-CSF' = @('RC.RP-01', 'PR.IR-03') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
    )
}
