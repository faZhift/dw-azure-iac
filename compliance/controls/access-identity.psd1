# Access control (AC) and identification & authentication (IA).
@{
    Controls = @(
        @{
            Id             = 'AC-2'
            Title          = 'Account management'
            Status         = 'Partially implemented'
            Responsibility = 'Shared'
            Implementation = 'Human identities are Microsoft Entra ID accounts managed by the ETSU tenant (joiner/mover/leaver is ETSU''s process). The environment itself creates no local accounts: SQL servers are Entra-only (azuread_authentication_only = true), Key Vaults use Azure RBAC, and Terraform state storage has shared keys disabled. The single human account (the system owner) is permanent subscription Owner (the break-glass account) and holds its data roles just-in-time (PIM-eligible, stage 08g); the pipeline runs as its own managed identities. Access is granted only through Terraform-managed role assignments and PIM eligibilities in terraform/shared/identity (tier 0). The quarterly access review (scripts/Export-AccessReview.ps1) also covers Azure DevOps: project and collection administrator group members, and each Library variable group''s pipeline permissions and checks (added 2026-10-16 from Microsoft''s Azure DevOps SOC 2 complementary user entity control).'
            Evidence       = @('repo:terraform/modules/database/main.tf', 'repo:terraform/modules/secrets/main.tf', 'repo:terraform/shared/state/main.tf', 'doc:POL-ACCESS', 'repo:scripts/Export-AccessReview.ps1')
            Gaps           = @(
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
            Implementation = 'One person writes, approves and applies every change. This is a documented, accepted risk (REG-RISK-ACCEPT) with compensating controls: every change is a pull request with a pipeline dry run and a recorded approval; production applies need an explicit approval in Azure DevOps; history is immutable in git and the pipeline; nightly drift detection catches out-of-band changes. Separation between deploying and access administration (stage 08b, owner 2026-10-09): the pipeline identities cannot change their own permissions - those live only in terraform/shared/identity (tier 0), applied as the owner from the PC agent. Stage 08d (owner 2026-10-11): the identities hold no role-granting right at all, and their resource role (role-iaclab-pipeline-deployer, Contributor minus managed identities, federated credentials, identity attachment, Managed DevOps Pools and Dev Centers) cannot change who they are or where they run - the runners and identities are tier 0 too (terraform/shared/cicd-wus, cicd-cnc). Stage 08g (owner 2026-10-11): an attribute-based access control condition on the identities'' state role refuses every blob operation on tier-0 state files, so the pipeline can neither read nor rewrite tier 0''s state; the Access checks stage proves it from the pipeline identity on every run, together with the absence of any role-granting right. The company''s designed separation of duties - eleven rules, an access matrix by role and a responsibility matrix - is in ORG-ROLES; stage 07 enforces the rules Azure can and proves them with tests.'
            Evidence       = @('doc:REG-RISK-ACCEPT', 'doc:ORG-ROLES', 'doc:PROC-CHANGE', 'repo:azure-pipelines.yml', 'repo:terraform/shared/identity/main.tf')
            Gaps           = @(
                @{ Id = 'GAP-AC-SOD'; Description = 'No second person to review or approve changes.'; Blocker = 'Organizational'; Cost = 'A second qualified person'; RequiredBy = @('ISO27001', 'SOC2', 'PCI-DSS', 'NIST-800-53', 'NIST-800-171'); Remediation = 'Would add a second reviewer as a required PR approver and production approver in Azure DevOps. Accepted as a risk for a one-person environment.' }
            )
        }
        @{
            Id             = 'AC-6'
            Title          = 'Least privilege'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'The pipeline runs as dedicated managed identities (id-iaclab-pipeline-wus/-cnc, stage 08d) with least-privilege roles defined in tier 0: role-iaclab-pipeline-deployer (Contributor minus identities, federated credentials, Managed DevOps Pools and Dev Centers), Resource Policy Contributor, a locks-only custom role, and data roles on exactly the scopes it uses - state through an attribute-based access control condition that refuses tier-0 state. No role-granting right. The owner''s data roles are just-in-time (stage 08g): Privileged Identity Management (PIM) eligible Storage Blob Data Contributor and Key Vault Secrets Officer on the resource groups that need them, activated for at most 4 hours with a reason and multi-factor authentication (activation rules are Terraform too); the only standing data role is role-iaclab-tier0-state, conditioned to tier-0 state. The Access checks stage proves the pipeline identity''s limits on every run.'
            Evidence       = @('repo:terraform/shared/identity/main.tf', 'repo:azure-pipelines.yml', 'doc:POL-ACCESS', 'build:241', 'build:245', 'build:250')
            Gaps           = @(
                @{ Id = 'GAP-AC-STANDING-OWNER'; Description = 'Partially remediated (stage 08g, 2026-10-11). Remediated: the owner''s data roles are just-in-time (PIM-eligible, 4 hours, reason, multi-factor authentication; deploys #20261011.15 and #20261011.19). Remaining by design: the owner''s account is permanent subscription Owner (the break-glass account) and a standing member of grp-iaclab-sql-admins (PIM for Groups needs a Microsoft Entra directory role and Microsoft Graph permissions this tenant''s sign-in cannot provide, checked 2026-10-11; the disaster-recovery drill''s SQL checks ran as the owner until stage 08f, and run on the pools as the pipeline identities since).'; Blocker = 'Organizational'; Cost = '$0 here; in an enterprise, a second administrator and two dedicated emergency accounts'; RequiredBy = @('PCI-DSS', 'NIST-800-53', 'SOC2'); Remediation = 'Accepted as an exception by the owner (2026-10-11) for a one-person environment. Compensating: Owner grants no data access (blob or secret reads need a PIM activation); alert-iaclab-security-changes emails on every role-assignment change, including each activation; the quarterly access review re-checks it; the pipeline, not the owner, makes every change. In an enterprise: nobody holds standing Owner - administrators are PIM-eligible for Owner with approval by a second person and a short activation window; two cloud-only emergency (break-glass) accounts hold standing Global Administrator and Owner, protected by phishing-resistant multi-factor authentication (FIDO2 keys kept in a safe), excluded from normal sign-in, alerted on every sign-in and tested quarterly; SQL admin membership is PIM for Groups, assigned by an identity administrator.' }
            )
        }
        @{
            Id             = 'AC-11'
            Title          = 'Device lock'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'The only device used to reach the platform is the owner''s workstation (Windows 11 Pro). POL-AUP requires a screen lock after 5 minutes or less. Read back on 2026-10-17: Local Security Policy "Interactive logon: Machine inactivity limit" is 300 seconds, so Windows locks the session after 5 minutes without input even when an application keeps the PC awake; behind it, the display turns off and the PC sleeps after 15 minutes, and a password is required on wake. Unlocking needs the owner''s Windows sign-in. Set on 2026-10-17 and recorded in REG-CHANGES-MANUAL. Azure lists this as a complementary user entity responsibility in its SOC 2 report (REG-SUPPLIERS).'
            Evidence       = @('doc:POL-AUP', 'doc:REG-CHANGES-MANUAL', 'doc:REG-SUPPLIERS')
        }
        @{
            Id             = 'AC-22'
            Title          = 'Publicly accessible content'
            Status         = 'Planned'
            Responsibility = 'Customer'
            Implementation = 'Nothing is publicly accessible today: the review apps admit only the owner''s address and the pipeline''s agents, and every storage account and Key Vault denies public network access. The showcase design (owner, 2026-10-25, ADR-0015) opens the production app to visitors: only the pipeline publishes, from a commit reviewed in a pull request (the owner is the designated reviewer of public content); the public edition is built through a reviewed publication filter (compliance/publication.psd1: replacements, blocked patterns, omitted files) with a fail-closed leak check; visitors cannot add content (every session a sandbox, no uploads). Built so far (S-2, 2026-10-26): the public edition and its leak check run on every pull request and deploy - a build fails on any GUID, unlisted email address, phone number, public IPv4 address, private Azure DevOps link, shared access signature, the university''s name or the exact value of a contacts secret; each rule is proven by planted examples. S-3a: the app serves only the public edition, and every session is a sandbox - a visitor''s coding and productions never reach the ledger or storage, nor another visitor. S-4c: the live posture and the public edition are published by the pipeline only, leak-checked, into a write-once container the app can only read; the app serves a snapshot only when every file matches its manifest''s SHA-256.'
            Evidence       = @('repo:docs/design-showcase.md', 'repo:docs/adr/0015-a-public-showcase-with-private-writes.md', 'repo:compliance/publication.psd1', 'repo:compliance/tools/Test-PublicEdition.ps1')
            Gaps           = @(
                @{ Id = 'GAP-AC-PUBLIC-CONTENT'; Description = 'The showcase''s publication controls are partly built: the publication filter and its leak check (S-2), the visitor sandbox and rate limits (S-3a), the front door and its pages (S-3b), the live posture and the public edition from evidence (S-4) exist; the opened door (S-5) does not, so nothing is public yet.'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('NIST-800-53', 'NIST-800-171', 'SOC2', 'ISO27017'); Remediation = 'Built by the showcase pull requests: S-2 the public edition, publication filter and leak check; S-3 the visitor sandbox and rate limits; S-5 opens the production app and sets this control to Implemented with the first public build as evidence.' }
            )
        }
        @{
            Id             = 'IA-2'
            Title          = 'Identification and authentication (organizational users)'
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'Every human and pipeline action authenticates with Microsoft Entra ID (the ETSU tenant, which enforces its own multi-factor authentication: Microsoft Authenticator approval with number matching, evidence 2026-10-14). Every data role is a PIM activation that requires multi-factor authentication, whatever the tenant''s session reuse allows. No resource accepts passwords: SQL is Entra-only, storage has shared-key access disabled where it holds state, Key Vault uses RBAC.'
            Evidence       = @('repo:terraform/modules/database/main.tf', 'repo:terraform/shared/state/main.tf', 'doc:POL-ACCESS', 'repo:compliance/evidence/2026-10-14-etsu-mfa-prompt-redacted.jpg', 'repo:terraform/shared/identity/main.tf')
            Gaps           = @(
                @{ Id = 'GAP-IA-MFA-SESSION'; Description = 'ETSU''s tenant asks for multi-factor authentication at the owner''s first sign-in each day; later sign-ins that day reuse it without a prompt, and their tokens record only the methods used then - password, plus the device key through the Windows broker (amr pwd or pwd, rsa), not mfa (checked 2026-10-14 and 2026-10-15, after a fresh sign-in without the broker). The owner never uses "remember this device" (corrected 2026-10-15: an earlier version of this gap blamed it). This affects the owner''s standing Owner role (control plane) and the tier-0 pipeline stages, which run as the owner''s az login on the PC: Microsoft''s mandatory-MFA policy (sys.mfa-write, sys.mfa-delete) audited 616 of those writes in 30 days (to 2026-10-14) as made without MFA - if Microsoft or ETSU switches it to enforce, Azure asks for a fresh sign-in with MFA before a tier-0 apply.'; Blocker = 'Organizational'; Cost = '$0'; RequiredBy = @('PCI-DSS', 'NIST-800-171'); Remediation = 'To try: make az login --use-device-code the first sign-in of the day (in a private browser window), so the CLI''s session - refreshed for up to 90 days while in use - carries mfa; the sys.mfa audits then stop. Lasting: ask ETSU for a Conditional Access policy requiring multi-factor authentication for Azure management (the Windows Azure Service Management API) on every sign-in. Compensated meanwhile: every data role needs a PIM activation that requires multi-factor authentication (terraform/shared/identity), and every role change emails the owner (alert-iaclab-security-changes).' }
            )
        }
        @{
            Id             = 'IA-5'
            Title          = 'Authenticator management'
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'No passwords, keys or tokens are stored in the repo or used by resources: SQL has no SQL-auth admin password (Entra-only), the connection string in Key Vault contains no password, and every storage account is identity-only (shared keys off), enforced by the deny guardrail G4 (pa-iaclab-deny-guardrails, 2026-10-13) so no account can turn keys back on by any route. The one secret value (budget alert recipient) is a secret pipeline variable, not in the repo.'
            Evidence       = @('repo:terraform/modules/database/main.tf', 'repo:terraform/modules/monitoring/main.tf', 'repo:terraform/shared/subscription/guardrails.tf', 'repo:.gitignore', 'doc:STD-CRYPTO')
        }
    )
}
