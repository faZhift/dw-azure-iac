# Configuration management (CM), developer configuration management and
# testing (SA-10, SA-11) and flaw remediation (SI-2).
@{
    Controls = @(
        @{
            Id             = 'CM-2'
            Title          = 'Baseline configuration'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'The baseline IS the Terraform code on the main branch: every resource and setting is declared there, versioned in git, and the pipeline applies exactly that code. Provider versions are pinned with checksums in .terraform.lock.hcl files; the Terraform version is enforced by the pipeline.'
            Evidence       = @('repo:terraform', 'doc:PLAN-CONFIG', 'repo:azure-pipelines.yml')
        }
        @{
            Id             = 'CM-3'
            Title          = 'Configuration change control'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Every change is a pull request to a protected main branch: an automatic dry run (terraform plan of every affected root) must pass before merge; the merge runs the pipeline, which re-plans and applies each root only when it has changes, with a recorded manual approval for everything but dev and test until 2026-10-31 (Teardown mode (owner, 2026-10-31; ADR-0016): no approvals, an automated site guard instead). No portal or CLI changes (owner rule). Since 2026-10-17 the procedure defines three change classes (standard: documents or no-change plans; normal; emergency, with named triggers and a mandatory post-implementation review), maps the pull request to the change request and the merge plus production gates to change-board approval, and records every failed or emergency change in REG-CHANGES-PIR and every change the pipeline cannot make in REG-CHANGES-MANUAL. Production changes follow a change-window policy (no normal changes in the 48 hours before a client production).'
            Evidence       = @('doc:PROC-CHANGE', 'repo:azure-pipelines.yml', 'doc:GEN-CHANGELOG', 'doc:REF-CICD', 'doc:REG-CHANGES-PIR', 'doc:REG-CHANGES-MANUAL', 'repo:.azuredevops/pull_request_template.md')
        }
        @{
            Id             = 'CM-4'
            Title          = 'Impact analyses'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Every pull request is analyzed before it merges: the pull request template asks for the expected plan of every affected root, the risk and impact (what could break, how far it reaches, anything replaced or irreversible, anything sent to Azure for the first time in production) and a rollback plan; the automatic dry run then produces a real terraform plan of each affected root and a Checkov security scan, and the owner compares each plan with the expected one before merging and again at each production gate. Changes are proven in dev (and in test until it was destroyed, wind-down W-4, 2026-10-31; ADR-0016) before production; a request only production can exercise is named as such in its pull request (lesson of PIR-2026-001).'
            Evidence       = @('repo:.azuredevops/pull_request_template.md', 'doc:PROC-CHANGE', 'doc:REG-CHANGES-PIR', 'repo:scripts/generate-pipeline.py')
        }
        @{
            Id             = 'CM-5'
            Title          = 'Access restrictions for change'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'Teardown mode (owner, 2026-10-31; ADR-0016): the environment approval, the build-validation policy, the lock-deletion verifications and the access checks were removed so the platform can be torn down without waiting on the owner; every plan''s site guard refuses to delete or replace the public site, its identity, the Terraform state or the evidence it is built from, and every job runs on the owner''s PC. Until then: the main branch is PR-only with a required build-validation dry run; production applies are gated by an Azure DevOps environment approval. The Terraform state accounts, the production flow-log accounts and the two compliance-evidence accounts carry CanNotDelete locks (lock-iaclab-cannotdelete), so no tool can delete them; a lock is lifted only by PR (switch storage_delete_locks), and any PR or plan that removes one waits for the owner''s manual verification in the pipeline. ReadOnly locks were considered and rejected: they block the setting updates Terraform makes. Dev and test storage stays unlocked so those environments remain easy to rebuild.'
            Evidence       = @('doc:PROC-CHANGE', 'doc:REF-CICD', 'repo:terraform/shared/state/main.tf', 'repo:terraform/modules/monitoring/main.tf', 'repo:terraform/modules/evidence/main.tf', 'repo:scripts/generate-pipeline.py')
            Mappings       = @{ 'CIS-AZURE' = @('9.3.9', '9.3.10', 'ST-16.14', 'ST-16.15') }
            MappingSource  = 'The four CIS lock recommendations cite the whole CIS Control 3, which CIS maps to no 800-53 control. Assessed directly 2026-09-30: CanNotDelete locks on the critical storage accounts (9.3.9, ST-16.14); ReadOnly locks considered and rejected (9.3.10, ST-16.15 ask only that they be considered).'
            Gaps           = @(
                @{ Id = 'GAP-CM-ADO-AS-CODE'; Description = 'The settings that control the pipeline itself - Azure DevOps branch policies, environment approvals and checks, Library permissions and checks - are changed by hand in the Azure DevOps console, not as code, so they have no pull request, dry run or drift detection of their own.'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('SOC2', 'PCI-DSS', 'NIST-800-53'); Remediation = 'Manage them with the azuredevops Terraform provider from a tier-0 root (owner to decide). Until then each change is recorded in REG-CHANGES-MANUAL the same day and reconciled quarterly against the Azure DevOps audit log, and the quarterly access review exports the current settings.' }
                @{ Id = 'GAP-CM-PORTAL'; Description = 'The owner could still change resources in the portal or CLI (policy, not technology, prevents it).'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('PCI-DSS', 'SOC2', 'NIST-800-53'); Remediation = 'Owner decision (future state): pipeline managed identity holds write access; humans become Reader. Until then every merge re-plans the roots it touches (nightly drift detection, phase C4, ran from 2026-10-06 to 2026-10-29; GAP-CA-NIGHTLY).' }
            )
        }
        @{
            Id             = 'CM-6'
            Title          = 'Configuration settings'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Security settings are declared in code and reviewed per PR: TLS 1.2 minimum on SQL and storage, HTTPS-only storage, no anonymous blob access, Entra-only SQL, RBAC-authorized Key Vault, identity-only storage (shared keys off), deny-by-default NSGs. The storage, SQL and Key Vault settings are also ENFORCED by Azure Policy deny guardrails (pa-iaclab-deny-guardrails, 2026-10-08): Azure refuses any create or update that would weaken them, by any route - pipeline, portal or CLI (G4, storage shared keys off, added 2026-10-13). G5-G8 (2026-10-14) add storage firewall Deny with the trusted-services bypass, Key Vault firewall and soft delete, Entra-only Log Analytics ingestion, and every resource in its resource group''s region. G9 (2026-10-17) adds no expired storage account keys and no classic storage accounts: every report-only policy that offers Deny now denies. G10 (2026-10-26, stage 07-10) adds App Service apps and slots HTTPS only; the review apps'' other hardening (TLS 1.2, FTP off, remote debugging off) has only report-only checks and is enforced by the web module and Checkov, and by drift detection when a merge re-plans the app''s root (nightly until 2026-10-29; GAP-CA-NIGHTLY).'
            Evidence       = @('repo:terraform/modules', 'doc:PLAN-CONFIG', 'policy:pa-iaclab-audit-cis-azure-2-0-0', 'repo:terraform/shared/subscription/guardrails.tf')
        }
        @{
            Id             = 'CM-7'
            Title          = 'Least functionality'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'NSGs deny all traffic not explicitly needed, including internet-bound outbound; the only outbound flows allowed from the app subnet are SQL (1433 to the data subnet; 1433 and 11000-11999 to the regional Sql service tag, the second range for SQL''s Redirect connection policy, 2026-10-25) and, for the stage 07 review app, Azure Storage (443, by regional service tag).'
            Evidence       = @('repo:terraform/modules/networking')
        }
        @{
            Id             = 'CM-8'
            Title          = 'System component inventory'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Terraform state is the authoritative inventory of every resource; the asset inventory document is generated from it on every merge. Every environment resource group carries workload, environment, managedBy and repo tags.'
            Evidence       = @('doc:GEN-INVENTORY', 'repo:terraform/modules/workload')
        }
        @{
            Id             = 'CM-12'
            Title          = 'Information location'
            Status         = 'Partially implemented'
            Responsibility = 'Shared'
            Implementation = 'Data locations are known and enforced: an Azure Policy (ETSU) restricts deployments to five regions; this environment uses West US (primary), Canada Central (disaster recovery) and North Central US (Terraform state of the region-less roots; each region also holds its own chain''s state). Geo-backups and geo-redundant storage replicate to Microsoft-managed storage in the paired regions East US and Canada East. Client terms state where copies of matter data are kept (owner, 2026-10-15).'
            Evidence       = @('doc:SYS-DESCRIPTION', 'doc:PLAN-BCDR')
            Gaps           = @(
                @{ Id = 'GAP-CM-RESIDENCY'; Description = 'Disaster-recovery copies are in Canada Central, so a client requiring US-only storage of its matter data could not be served as built. The lab is limited to its subscription''s allowed regions (owner, 2026-10-15).'; Blocker = 'Organizational'; Cost = '$0 in the lab; in production, a US region pair for primary and recovery (similar cost to today''s pair)'; RequiredBy = @('ISO27001', 'SOC2'); Remediation = 'In a production subscription: US-only primary and failover regions (for example West US with a US recovery region) for US-only clients, chosen per client at matter intake; the Terraform regions are variables already.' }
            )
        }
        @{
            Id             = 'SA-10'
            Title          = 'Developer configuration management'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'All infrastructure code lives in the Azure DevOps git repository; main is protected (PR-only), and every change is traceable from PR to pipeline run to applied plan. The pipeline definition itself is generated by scripts/generate-pipeline.py and checked on every PR, so it cannot be hand-edited unnoticed.'
            Evidence       = @('doc:PROC-CHANGE', 'doc:GEN-CHANGELOG', 'repo:scripts/generate-pipeline.py')
        }
        @{
            Id             = 'SA-11'
            Title          = 'Developer testing and evaluation'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Every PR runs terraform fmt and validate on every root, the compliance completeness check, and a real plan against Azure, and a static security scan of every root and module (Checkov, pinned version; it fails on any finding not fixed or accepted with a written reason on the resource itself - owner, 2026-10-06); changes promote dev then prod (dev, test, prod until wind-down W-4, 2026-10-31); disaster recovery paths are proven by drills with automatic login checks.'
            Evidence       = @('repo:azure-pipelines.yml', 'repo:scripts/generate-pipeline.py', 'doc:STD-SECDEV', 'doc:REF-DR-RUNBOOK')
        }
        @{
            Id             = 'SI-2'
            Title          = 'Flaw remediation'
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'All services are platform-as-a-service: Microsoft patches the underlying systems. The owner manages the tool chain: provider versions are pinned and upgraded by PR; the pipeline enforces the Terraform version, which is upgraded through a documented procedure. A monthly update review (owner''s cadence, 2026-10-07) compares every pinned tool and provider with its newest release (scripts/Get-UpdateReport.ps1) and is recorded in a PR; security fixes are upgraded promptly, other releases after a 7-day cool-down, new major versions planned as migrations.'
            Evidence       = @('doc:PROC-VULN', 'doc:REF-CICD', 'doc:STMT-SHARED-RESP', 'repo:scripts/Get-UpdateReport.ps1')
        }
    )
}
