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
            Mappings       = @{ 'ISO27001' = @('A.8.9'); 'NIST-CSF' = @('PR.PS-01'); 'NIST-800-171' = @('03.04.01') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'CM-3'
            Title          = 'Configuration change control'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Every change is a pull request to a protected main branch: an automatic dry run (terraform plan of every affected root) must pass before merge; the merge runs the pipeline, which re-plans and applies each root only when it has changes, with a recorded manual approval for everything but dev and test. No portal or CLI changes (owner rule).'
            Evidence       = @('doc:PROC-CHANGE', 'repo:azure-pipelines.yml', 'doc:GEN-CHANGELOG', 'doc:REF-CICD')
            Mappings       = @{ 'ISO27001' = @('A.8.32'); 'NIST-CSF' = @('PR.PS-01', 'ID.RA-07'); 'NIST-800-171' = @('03.04.03') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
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
            )
            Mappings       = @{ 'ISO27001' = @('A.8.32', 'A.8.4'); 'NIST-CSF' = @('PR.PS-01'); 'NIST-800-171' = @('03.04.05') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'CM-6'
            Title          = 'Configuration settings'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Security settings are declared in code and reviewed per PR: TLS 1.2 minimum on SQL and storage, HTTPS-only storage, no anonymous blob access, Entra-only SQL, RBAC-authorized Key Vault, identity-only state storage, deny-by-default NSGs.'
            Evidence       = @('repo:terraform/modules', 'doc:PLAN-CONFIG', 'policy:pa-iaclab-audit-cis-azure-2-0-0')
            Mappings       = @{ 'ISO27001' = @('A.8.9'); 'NIST-CSF' = @('PR.PS-01'); 'NIST-800-171' = @('03.04.02') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'CM-7'
            Title          = 'Least functionality'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'NSGs deny all traffic not explicitly needed, including internet-bound outbound; the only allowed flows are SQL (1433) from the app subnet to the data subnet and to the regional Sql service tag. No compute exists yet, so no software runs that needs restricting.'
            Evidence       = @('repo:terraform/modules/networking')
            Mappings       = @{ 'ISO27001' = @('A.8.19', 'A.8.20'); 'NIST-CSF' = @('PR.PS-05', 'PR.IR-01'); 'NIST-800-171' = @('03.04.06') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'CM-8'
            Title          = 'System component inventory'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Terraform state is the authoritative inventory of every resource; the asset inventory document is generated from it on every merge. Every environment resource group carries workload, environment, managedBy and repo tags.'
            Evidence       = @('doc:GEN-INVENTORY', 'repo:terraform/modules/workload')
            Mappings       = @{ 'ISO27001' = @('A.5.9'); 'NIST-CSF' = @('ID.AM-01', 'ID.AM-02'); 'NIST-800-171' = @('03.04.10') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'CM-12'
            Title          = 'Information location'
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'Data locations are known and enforced: an Azure Policy (ETSU) restricts deployments to five regions; this environment uses West US (primary), Canada Central (disaster recovery) and North Central US (Terraform state). Geo-backups replicate to Microsoft-managed storage in the paired regions East US and Canada East.'
            Evidence       = @('doc:SYS-DESCRIPTION', 'doc:PLAN-BCDR')
            Mappings       = @{ 'ISO27001' = @('A.5.9', 'A.5.12'); 'NIST-CSF' = @('ID.AM-07'); 'NIST-800-171' = @('03.04.11') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'SA-10'
            Title          = 'Developer configuration management'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'All infrastructure code lives in the Azure DevOps git repository; main is protected (PR-only), and every change is traceable from PR to pipeline run to applied plan. The pipeline definition itself is generated by scripts/generate-pipeline.py and checked on every PR, so it cannot be hand-edited unnoticed.'
            Evidence       = @('doc:PROC-CHANGE', 'doc:GEN-CHANGELOG', 'repo:scripts/generate-pipeline.py')
            Mappings       = @{ 'ISO27001' = @('A.8.25', 'A.8.32'); 'NIST-CSF' = @('PR.PS-06'); 'NIST-800-171' = @('03.16.01') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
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
            Mappings       = @{ 'ISO27001' = @('A.8.29', 'A.8.28'); 'NIST-CSF' = @('PR.PS-06'); 'NIST-800-171' = @('03.16.01') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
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
            Mappings       = @{ 'ISO27001' = @('A.8.8'); 'NIST-CSF' = @('PR.PS-02', 'ID.RA-01'); 'NIST-800-171' = @('03.14.01') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
    )
}
