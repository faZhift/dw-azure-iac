# Access control (AC) and identification & authentication (IA).
@{
    Controls = @(
        @{
            Id             = 'AC-2'
            Title          = 'Account management'
            Status         = 'Partially implemented'
            Responsibility = 'Shared'
            Implementation = 'Human identities are Microsoft Entra ID accounts managed by the ETSU tenant (joiner/mover/leaver is ETSU''s process). The environment itself creates no local accounts: SQL servers are Entra-only (azuread_authentication_only = true), Key Vaults use Azure RBAC, and Terraform state storage has shared keys disabled. The single human account (the system owner) holds every role; access is granted only through Terraform-managed role assignments.'
            Evidence       = @('repo:terraform/modules/database/main.tf', 'repo:terraform/modules/secrets/main.tf', 'repo:terraform/shared/state/main.tf', 'doc:POL-ACCESS', 'repo:scripts/Export-AccessReview.ps1')
            Gaps           = @(
                @{ Id = 'GAP-AC-REVIEW'; Description = 'The quarterly access review is defined (owner''s cadence, 2026-10-07; scripts/Export-AccessReview.ps1, procedure in POL-ACCESS) and the first export is prepared, but no review has been signed off by the owner yet.'; Blocker = 'Organizational'; Cost = '$0'; RequiredBy = @('ISO27001', 'SOC2', 'PCI-DSS', 'HIPAA', 'NIST-800-53'); Remediation = 'Owner reviews the 2026-10-07 export and records the sign-off in the POL-ACCESS review log by PR; then every quarter.' }
                @{ Id = 'GAP-AC-ROOT-ACCESS'; Description = 'Found by the first access review (2026-10-07): two accounts outside this project hold User Access Administrator at the tenant root, inherited by this subscription (tenant administrators'' elevated access), which lets them grant themselves any role here.'; Blocker = 'Organizational'; Cost = '$0'; RequiredBy = @('ISO27001', 'SOC2', 'PCI-DSS', 'NIST-800-53'); Remediation = 'Accepted as an exception by the owner (2026-10-07): ETSU will not remove its tenant administrators'' root-level access. Compensating: alert-iaclab-security-changes emails the owner on every role-assignment change in this subscription, so a tenant administrator granting themselves a role here is seen within minutes; the quarterly access review re-checks the root assignments. Revisit if ETSU''s policy changes.' }
            )
        }
        @{
            Id             = 'AC-3'
            Title          = 'Access enforcement'
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'Azure RBAC enforces every management-plane action; data-plane access is also identity-based: Key Vault (RBAC authorization), SQL (Entra ID only), state storage (Storage Blob Data Contributor, no shared keys). Azure enforces the decisions; Terraform defines who holds which role.'
            Evidence       = @('repo:terraform/modules/secrets/main.tf', 'repo:terraform/modules/database/main.tf', 'repo:terraform/shared/state/main.tf')
        }
        @{
            Id             = 'AC-5'
            Title          = 'Separation of duties'
            Status         = 'Risk accepted'
            Responsibility = 'Customer'
            Implementation = 'One person writes, approves and applies every change. This is a documented, accepted risk (REG-RISK-ACCEPT) with compensating controls: every change is a pull request with a pipeline dry run and a recorded approval; production applies need an explicit approval in Azure DevOps; history is immutable in git and the pipeline; nightly drift detection catches out-of-band changes. Separation between deploying and access administration (stage 08b, owner 2026-10-09): the pipeline identities cannot change their own permissions - those live only in terraform/shared/identity (tier 0), applied as the owner from the PC agent. Stage 08d (owner 2026-10-11): the identities hold no role-granting right at all, and their resource role (role-iaclab-pipeline-deployer, Contributor minus managed identities, federated credentials, identity attachment, Managed DevOps Pools and Dev Centers) cannot change who they are or where they run - the runners and identities are tier 0 too (terraform/shared/cicd-wus, cicd-cnc). Stage 08g (owner 2026-10-11): an attribute-based access control condition on the identities'' state role refuses every blob operation on tier-0 state files, so the pipeline can neither read nor rewrite tier 0''s state; the Access checks stage proves it from the pipeline identity on every run, together with the absence of any role-granting right.'
            Evidence       = @('doc:REG-RISK-ACCEPT', 'doc:PROC-CHANGE', 'repo:azure-pipelines.yml', 'repo:terraform/shared/identity/main.tf')
            Gaps           = @(
                @{ Id = 'GAP-AC-SOD'; Description = 'No second person to review or approve changes.'; Blocker = 'Organizational'; Cost = 'A second qualified person'; RequiredBy = @('ISO27001', 'SOC2', 'PCI-DSS', 'NIST-800-53', 'NIST-800-171'); Remediation = 'Would add a second reviewer as a required PR approver and production approver in Azure DevOps. Accepted as a risk for a one-person environment.' }
            )
        }
        @{
            Id             = 'AC-6'
            Title          = 'Least privilege'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'Data-plane roles are scoped narrowly (e.g. Storage Blob Data Contributor on the state accounts only; Key Vault Secrets Officer on each vault). The owner, however, holds standing subscription Owner rights, and the pipeline runs as that same identity.'
            Evidence       = @('repo:terraform/shared/state/main.tf', 'repo:terraform/modules/secrets/main.tf')
            Gaps           = @(
                @{ Id = 'GAP-AC-STANDING-OWNER'; Description = 'Standing (always-on) Owner rights and data roles for the human account; no just-in-time elevation.'; Blocker = 'Planned'; Cost = '$0 (Microsoft Entra ID P2 is included in the owner''s A5 student licence, checked 2026-10-09)'; RequiredBy = @('PCI-DSS', 'NIST-800-53', 'SOC2'); Remediation = 'Stage 08c: the owner''s data roles become PIM-eligible (up to 4 hours, reason and MFA), SQL admin becomes a group with PIM for Groups. Owner itself stays permanent as the break-glass account (owner''s rule), watched by the security-change alert and the quarterly access review.' }
                @{ Id = 'GAP-AC-PIPELINE-ID'; Description = 'The pipeline runs as the owner''s account instead of a dedicated identity.'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('ISO27001', 'PCI-DSS', 'NIST-800-53', 'SOC2'); Remediation = 'Stage 08 (owner, 2026-10-09): managed identities id-iaclab-pipeline-wus/-cnc (08a) with least-privilege roles defined in tier 0 (08b); the pipeline switches to them in 08d.' }
            )
        }
        @{
            Id             = 'IA-2'
            Title          = 'Identification and authentication (organizational users)'
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'Every human and pipeline action authenticates with Microsoft Entra ID (the ETSU tenant, which enforces its own multi-factor authentication). No resource accepts passwords: SQL is Entra-only, storage has shared-key access disabled where it holds state, Key Vault uses RBAC.'
            Evidence       = @('repo:terraform/modules/database/main.tf', 'repo:terraform/shared/state/main.tf', 'doc:POL-ACCESS')
            Gaps           = @(
                @{ Id = 'GAP-IA-MFA-EVIDENCE'; Description = 'MFA is enforced by ETSU''s tenant; no evidence of the Conditional Access policy is held here.'; Blocker = 'Organizational'; Cost = '$0'; RequiredBy = @('PCI-DSS', 'HIPAA', 'NIST-800-171', 'SOC2'); Remediation = 'Obtain a written statement or screenshot of the ETSU MFA requirement and store it as evidence (owner action).' }
            )
        }
        @{
            Id             = 'IA-5'
            Title          = 'Authenticator management'
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'No passwords, keys or tokens are stored in the repo or used by resources: SQL has no SQL-auth admin password (Entra-only), the connection string in Key Vault contains no password, and state storage is identity-only. The one secret value (budget alert recipient) is a secret pipeline variable, not in the repo.'
            Evidence       = @('repo:terraform/modules/database/main.tf', 'repo:.gitignore', 'doc:STD-CRYPTO')
            Gaps           = @(
                @{ Id = 'GAP-IA-SHAREDKEY-FLOWLOGS'; Description = 'The flow-log storage accounts still allow shared-key (account key) access.'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('CIS-AZURE', 'MCSB', 'PCI-DSS'); Remediation = 'Set shared_access_key_enabled = false (phase C4, after confirming flow logs work with identity-only access).' }
            )
        }
    )
}
