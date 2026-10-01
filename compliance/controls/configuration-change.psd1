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
            Implementation = 'Every change is a pull request to a protected main branch: an automatic dry run (terraform plan of every affected root) must pass before merge; the merge runs the pipeline, which re-plans and applies each root only when it has changes, with a recorded manual approval for everything but dev and test. No portal or CLI changes (owner rule).'
            Evidence       = @('doc:PROC-CHANGE', 'repo:azure-pipelines.yml', 'doc:GEN-CHANGELOG', 'doc:REF-CICD')
        }
        @{
            Id             = 'CM-5'
            Title          = 'Access restrictions for change'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'The main branch is PR-only with a required build-validation dry run; production applies are gated by an Azure DevOps environment approval.'
            Evidence       = @('doc:PROC-CHANGE', 'doc:REF-CICD')
            Gaps           = @(
                @{ Id = 'GAP-CM-PORTAL'; Description = 'The owner could still change resources in the portal or CLI (policy, not technology, prevents it).'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('PCI-DSS', 'SOC2', 'NIST-800-53'); Remediation = 'Owner decision (future state): pipeline managed identity holds write access; humans become Reader. Until then drift detection (GAP-CA-DRIFT) detects out-of-band changes.' }
                @{ Id = 'GAP-CM-RESOURCE-LOCKS'; Description = 'No Azure Resource Manager locks: nothing but permissions stops a storage account (or its resource group) being deleted by mistake. CIS Foundations 9.3.9/9.3.10 and Storage Services 16.14/16.15 recommend delete (and considering read-only) locks; found 2026-09-30 while cataloguing CIS v6.0.0.'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('CIS-AZURE'); Remediation = 'Phase C4: decide by PR whether to add CanNotDelete locks (azurerm_management_lock) on production storage accounts. Trade-off: a lock also blocks Terraform''s own deletes, so a resource replacement or disaster-recovery drill would first need a PR that lifts the lock. Once assessed, CM-5 can claim those four CIS recommendations with an evidenced Mappings entry.' }
            )
        }
        @{
            Id             = 'CM-6'
            Title          = 'Configuration settings'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Security settings are declared in code and reviewed per PR: TLS 1.2 minimum on SQL and storage, HTTPS-only storage, no anonymous blob access, Entra-only SQL, RBAC-authorized Key Vault, identity-only state storage, deny-by-default NSGs.'
            Evidence       = @('repo:terraform/modules', 'doc:PLAN-CONFIG', 'policy:pa-iaclab-audit-cis-azure-2-0-0')
        }
        @{
            Id             = 'CM-7'
            Title          = 'Least functionality'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'NSGs deny all traffic not explicitly needed, including internet-bound outbound; the only allowed flows are SQL (1433) from the app subnet to the data subnet and to the regional Sql service tag. No compute exists yet, so no software runs that needs restricting.'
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
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'Data locations are known and enforced: an Azure Policy (ETSU) restricts deployments to five regions; this environment uses West US (primary), Canada Central (disaster recovery) and North Central US (Terraform state). Geo-backups replicate to Microsoft-managed storage in the paired regions East US and Canada East.'
            Evidence       = @('doc:SYS-DESCRIPTION', 'doc:PLAN-BCDR')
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
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'Every PR runs terraform fmt and validate on every root, the compliance completeness check, and a real plan against Azure; changes promote dev then test then prod; disaster recovery paths are proven by drills with automatic login checks.'
            Evidence       = @('repo:azure-pipelines.yml', 'doc:REF-DR-RUNBOOK')
            Gaps           = @(
                @{ Id = 'GAP-SA-IAC-SCAN'; Description = 'No static security scanning of the Terraform code.'; Blocker = 'Planned'; Cost = '$0 (Checkov, open source)'; RequiredBy = @('PCI-DSS', 'SOC2', 'NIST-800-53', 'ISO27001'); Remediation = 'Phase C4: Checkov in the Validate stage; findings either fixed or recorded as accepted risks.' }
            )
        }
        @{
            Id             = 'SI-2'
            Title          = 'Flaw remediation'
            Status         = 'Partially implemented'
            Responsibility = 'Shared'
            Implementation = 'All services are platform-as-a-service: Microsoft patches the underlying systems. The owner manages the tool chain: provider versions are pinned and upgraded by PR; the pipeline enforces the Terraform version, which is upgraded through a documented procedure.'
            Evidence       = @('doc:PROC-VULN', 'doc:REF-CICD', 'doc:STMT-SHARED-RESP')
            Gaps           = @(
                @{ Id = 'GAP-SI-UPDATE-CADENCE'; Description = 'No defined cadence for reviewing provider and tool updates.'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('PCI-DSS', 'ISO27001', 'NIST-800-53'); Remediation = 'Monthly update review recorded in a PR (phase C5 procedure).' }
            )
        }
    )
}
