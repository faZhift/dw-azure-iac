# System and communications protection (SC).
@{
    Controls = @(
        @{
            Id             = 'SC-7'
            Title          = 'Boundary protection'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'Each environment has a DMZ VNet and an internal VNet (app and data subnets), peered, with NSGs on every subnet that deny everything not explicitly allowed - including internet-bound outbound. SQL admits only the app subnet (virtual network rule via the Microsoft.Sql service endpoint) and the admin''s current public IP (firewall rule).'
            Evidence       = @('repo:terraform/modules/networking', 'repo:terraform/modules/database/main.tf', 'doc:SYS-DESCRIPTION')
            Gaps           = @(
                @{ Id = 'GAP-SC-SQL-PUBLIC'; Description = 'SQL servers have public network access enabled (restricted by firewall rules), not a private endpoint.'; Blocker = 'Budget'; Cost = 'About $7.30/month per private endpoint plus a private DNS zone (estimate to verify); planned for prod in stage 07'; RequiredBy = @('PCI-DSS', 'CIS-AZURE', 'MCSB', 'HIPAA'); Remediation = 'Would place prod SQL (and DR) behind private endpoints with public access disabled; admin access through a private path.' }
                @{ Id = 'GAP-SC-KV-PUBLIC'; Description = 'Key Vaults accept connections from public networks (RBAC-protected).'; Blocker = 'Budget'; Cost = 'About $7.30/month per private endpoint (estimate to verify)'; RequiredBy = @('CIS-AZURE', 'MCSB', 'PCI-DSS'); Remediation = 'Would add private endpoints and disable public access; interim: restrict Key Vault firewall to the admin IP (phase C4, $0).' }
            )
            Mappings       = @{ 'ISO27001' = @('A.8.20', 'A.8.22'); 'NIST-CSF' = @('PR.IR-01'); 'NIST-800-171' = @('03.13.01') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'SC-8'
            Title          = 'Transmission confidentiality and integrity'
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'TLS 1.2 is the minimum on SQL servers and storage accounts; storage is HTTPS-only; SQL connection strings require Encrypt=True and TrustServerCertificate=False (verified by the pipeline''s login checks); prod''s DNS alias stays under database.windows.net so the certificate remains valid.'
            Evidence       = @('repo:terraform/modules/database/main.tf', 'repo:terraform/modules/monitoring/main.tf', 'repo:terraform/scripts/test-sql-login.ps1', 'doc:STD-CRYPTO')
            Mappings       = @{ 'ISO27001' = @('A.8.24', 'A.5.14'); 'NIST-CSF' = @('PR.DS-02'); 'NIST-800-171' = @('03.13.08') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'SC-12'
            Title          = 'Cryptographic key establishment and management'
            Status         = 'Partially implemented'
            Responsibility = 'Shared'
            Implementation = 'Encryption keys for data at rest are platform-managed by Microsoft (rotation and protection inherited). Application secrets live in Key Vault (RBAC, soft delete 7 days).'
            Evidence       = @('repo:terraform/modules/secrets/main.tf', 'doc:STD-CRYPTO')
            Gaps           = @(
                @{ Id = 'GAP-SC-KV-PURGE'; Description = 'Key Vault purge protection is off (chosen so the lab can be rebuilt); a deleted vault could be permanently purged within its retention window.'; Blocker = 'Planned'; Cost = '$0 (trade-off: a purged-protected vault name stays reserved for the retention period)'; RequiredBy = @('CIS-AZURE', 'MCSB', 'PCI-DSS'); Remediation = 'Enable purge protection and raise soft-delete retention to 90 days (phase C4, owner decision on the trade-off).' }
                @{ Id = 'GAP-SC-CMK'; Description = 'No customer-managed keys (CMK) for data at rest.'; Blocker = 'Budget'; Cost = 'Key Vault Premium/HSM keys plus operational overhead; small in dollars, significant in complexity'; RequiredBy = @('PCI-DSS'); Remediation = 'Would use customer-managed keys in Key Vault for SQL TDE (Transparent Data Encryption) and storage, with annual rotation. Platform-managed keys satisfy most frameworks; recorded as a considered option.' }
            )
            Mappings       = @{ 'ISO27001' = @('A.8.24'); 'NIST-CSF' = @('PR.DS-01'); 'NIST-800-171' = @('03.13.10') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'SC-13'
            Title          = 'Cryptographic protection'
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'Only FIPS-approved algorithms are used by the Azure services in scope (AES-256 at rest, TLS 1.2+ in transit), as documented by Microsoft; no custom cryptography.'
            Evidence       = @('doc:STD-CRYPTO', 'doc:STMT-SHARED-RESP')
            Mappings       = @{ 'ISO27001' = @('A.8.24'); 'NIST-CSF' = @('PR.DS-01', 'PR.DS-02'); 'NIST-800-171' = @('03.13.11') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'SC-28'
            Title          = 'Protection of information at rest'
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'Azure SQL Transparent Data Encryption and Azure Storage Service Encryption are on by default (AES-256, platform-managed keys) for every database, backup, storage account and Log Analytics workspace.'
            Evidence       = @('doc:STD-CRYPTO', 'doc:STMT-SHARED-RESP')
            Mappings       = @{ 'ISO27001' = @('A.8.24'); 'NIST-CSF' = @('PR.DS-01'); 'NIST-800-171' = @('03.13.08') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
    )
}
