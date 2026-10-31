# System and communications protection (SC).
@{
    Controls = @(
        @{
            Id             = 'SC-7'
            Title          = 'Boundary protection'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'Each environment has a DMZ VNet and an internal VNet (app and data subnets), peered, with NSGs on every subnet that deny everything not explicitly allowed - including internet-bound outbound. SQL admits only the app subnet (virtual network rule via the Microsoft.Sql service endpoint), the pipeline''s agent subnet in its region and the admin''s current public IP (firewall rule). Since stage 08f the pipeline runs inside its own VNets (vnet-iaclab-cicd-wus / -cnc, NSG denying all inbound, VNet flow logs for 365 days), and every storage account and Key Vault refuses all networks except the two agent subnets (service endpoints), the owner''s PC and trusted Azure services (firewall default Deny, 2026-10-14, after a day of logs showed every real caller admitted; the three state accounts one at a time, after a canary proved object replication passes the firewall); auditors are admitted to the evidence accounts only, by address, for the length of an engagement. Azure Policy deny guardrails G5 and G6 (2026-10-14) refuse any storage account or Key Vault whose firewall would be opened.'
            Evidence       = @('repo:terraform/modules/networking', 'repo:terraform/modules/database/main.tf', 'doc:SYS-DESCRIPTION')
            Gaps           = @(
                @{ Id = 'GAP-SC-SQL-PUBLIC'; Description = 'SQL servers have public network access enabled (restricted by firewall rules), not a private endpoint.'; Blocker = 'Budget'; Cost = 'About $7.30/month per private endpoint plus a private DNS zone (estimate to verify); planned for prod in stage 07'; RequiredBy = @('PCI-DSS', 'CIS-AZURE', 'MCSB', 'HIPAA'); Remediation = 'Would place prod SQL (and DR) behind private endpoints with public access disabled; admin access through a private path.' }
                @{ Id = 'GAP-SC-KV-PUBLIC'; Description = 'Partially remediated (stage 08f, 2026-10-14): every Key Vault''s firewall is Deny, admitting only the two agent subnets (service endpoints), the owner''s PC and trusted Azure services. Remaining: the vaults keep a public endpoint (firewalled) rather than a private endpoint with public access disabled.'; Blocker = 'Budget'; Cost = 'About $7.30/month per private endpoint plus a private DNS zone (estimate to verify)'; RequiredBy = @('CIS-AZURE', 'MCSB', 'PCI-DSS'); Remediation = 'Would add private endpoints in the agent VNets and disable public network access; the owner''s PC would then need a private path (VPN) as well.' }
            )
        }
        @{
            Id             = 'SC-5'
            Title          = 'Denial-of-service protection'
            Status         = 'Partially implemented'
            Responsibility = 'Shared'
            Implementation = 'Azure protects the App Service front end against network-layer floods (DDoS infrastructure protection, part of the platform). The public review app (showcase S-5, 2026-10-29) adds its own: per-address rate limits of 120 requests and 40 POSTs a minute (then 429 with Retry-After), keyed by the address App Service''s front end appends; 4 KB form bodies and no uploads; bounded sandbox memory (2 MB each, 48 MB in all); one instance with no autoscale, so a flood can''t run up the bill (B1 at a fixed price until wind-down W-5; F1, free, since - where a flood that used up its daily CPU or outbound-data quota would stop the site with 403 until midnight UTC, a risk accepted in R-30); the workspaces'' daily ingestion caps, with an alert when one is reached; and alert-iaclab-review-requests-prod-wus, which emails the owner when the app gets more than 1,000 requests in 15 minutes (the 14-day peak before opening was 84). Closing the door is one line in a pull request (docs/operations.md).'
            Evidence       = @('repo:app/review/src/ratelimit.ts', 'repo:terraform/shared/subscription/alerts.tf', 'repo:docs/design-showcase.md', 'repo:docs/operations.md')
            Gaps           = @(
                @{ Id = 'GAP-SC-WAF'; Description = 'No web application firewall or DDoS Network Protection in front of the public app: an application-layer flood spread over many addresses is held back only by the per-address rate limit and the single instance, and would show as a slow or unavailable showcase until the door is closed.'; Blocker = 'Budget'; Cost = 'Azure Front Door Standard with custom WAF rules (rate limiting) about $35/month plus traffic; managed OWASP rule sets need Premium, about $330/month; DDoS Network Protection about $2,944/month (estimates to verify)'; RequiredBy = @('NIST-800-53', 'SOC2', 'PCI-DSS', 'ISO27017'); Remediation = 'Would put Azure Front Door in front of prod with WAF rate and managed rules, admit only the AzureFrontDoor.Backend service tag at the app, and take the client address from Front Door''s header; deferred for the budget (one $100 credit for 12 months). Compensating: the per-address rate limit, the request-spike alert and the one-line close-the-door step.' }
            )
        }
        @{
            Id             = 'SC-8'
            Title          = 'Transmission confidentiality and integrity'
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'TLS 1.2 is the minimum on SQL servers and storage accounts; storage is HTTPS-only; SQL connection strings require Encrypt=True and TrustServerCertificate=False (verified by the pipeline''s login checks); prod''s DNS alias stays under database.windows.net so the certificate remains valid.'
            Evidence       = @('repo:terraform/modules/database/main.tf', 'repo:terraform/modules/monitoring/main.tf', 'repo:terraform/scripts/test-sql-login.ps1', 'doc:STD-CRYPTO')
        }
        @{
            Id             = 'SC-12'
            Title          = 'Cryptographic key establishment and management'
            Status         = 'Partially implemented'
            Responsibility = 'Shared'
            Implementation = 'Encryption keys for data at rest are platform-managed by Microsoft (rotation and protection inherited). Application secrets live in Key Vault (RBAC; soft delete 90 days on every vault since 2026-10-25 - prod and prod-dr recreated in PR 3c after Azure purged the 7-day vaults, dev and test replaced in PR 3d; purge protection on the prod and prod-dr vaults since 2026-10-13, so a deleted production vault can always be recovered for 90 days). Prod''s application secrets are entered once in an Azure DevOps secret variable group and written write-only (never in Terraform state or the saved plan) to both prod vaults; a declared secret with no value fails the pipeline, and a secret found in a vault but not declared raises a warning on every apply. Since 2026-10-16 only the production apply stages can read that variable group: plans (pull-request dry runs, and the nightly drift run while it ran) receive placeholders, which is safe because the values are write-only, and an Azure DevOps branch control check on the group admits only runs from refs/heads/main while its branch protection is in force, so even a pull request that rewrites the pipeline cannot reach the values (shown in the quarterly access review export).'
            Evidence       = @('repo:terraform/modules/secrets/main.tf', 'repo:terraform/environments/prod-secrets.json', 'repo:scripts/Export-AccessReview.ps1', 'doc:STD-CRYPTO')
            Gaps           = @(
                @{ Id = 'GAP-SC-CMK'; Description = 'No customer-managed keys (CMK) for data at rest.'; Blocker = 'Budget'; Cost = 'Key Vault Premium/HSM keys plus operational overhead; small in dollars, significant in complexity'; RequiredBy = @('PCI-DSS'); Remediation = 'Would use customer-managed keys in Key Vault for SQL TDE (Transparent Data Encryption) and storage, with annual rotation. Platform-managed keys satisfy most frameworks; recorded as a considered option.' }
            )
        }
        @{
            Id             = 'SC-13'
            Title          = 'Cryptographic protection'
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'Only FIPS-approved algorithms are used by the Azure services in scope (AES-256 at rest, TLS 1.2+ in transit), as documented by Microsoft; no custom cryptography.'
            Evidence       = @('doc:STD-CRYPTO', 'doc:STMT-SHARED-RESP')
        }
        @{
            Id             = 'SC-28'
            Title          = 'Protection of information at rest'
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'Azure SQL Transparent Data Encryption and Azure Storage Service Encryption are on by default (AES-256, platform-managed keys) for every database, backup, storage account and Log Analytics workspace.'
            Evidence       = @('doc:STD-CRYPTO', 'doc:STMT-SHARED-RESP')
        }
    )
}
