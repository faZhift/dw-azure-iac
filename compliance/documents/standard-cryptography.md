# Cryptography and key management standard

> **Status: populated** from the deployed system. It changes only through pull requests, in the same PR as the change it describes.

## 1. In transit

TLS 1.2 minimum on every SQL server and storage account; storage is
HTTPS-only; SQL clients must use `Encrypt=True` and
`TrustServerCertificate=False`. Prod's DNS alias stays under
`database.windows.net`, so the server certificate remains valid.

## 2. At rest

Azure SQL Transparent Data Encryption and Azure Storage encryption (AES-256)
with platform-managed keys, on by default for every database, backup, storage
account and Log Analytics workspace.

## 3. Keys and secrets

- Secrets live in Azure Key Vault (RBAC authorization, soft delete 7 days).
- No passwords are used for data access (Entra ID only). The repository holds
  no secrets; the one sensitive pipeline value is a secret variable.
- Purge protection on the prod and prod DR vaults (2026-10-13; irreversible); dev and test off by decision. Soft-delete retention is fixed at vault creation: 90 days on the prod and prod DR vaults (recreated in PR 3c, 2026-10-25); dev and test still 7 days until the follow-up PR replaces them (GAP-SC-KV-PURGE).
- Customer-managed keys: not adopted for platform data (Terraform state,
  logs, databases, evidence: cost and complexity; see
  {{link:REG-RISK-ACCEPT}}). **Adopted for client matter data** (stage 07,
  ADR-0014), section 4 below.

## 4. Matter keys (stage 07, owner's decisions 2026-10-17 and 2026-10-18)

In force from the first matter key (PR 07-5, dev first).

| Rule | Value |
|---|---|
| Where | A keys-only vault per environment (`kv-iaclab-keys-<env>-wus`), its own resource group, RBAC, firewall Deny, **purge protection and 90-day retention from creation** |
| Keys | One per matter (`key-matter-<matter id>`), used through an encryption scope that is the matter container's only scope; one per matter storage account (`key-matter-account`) for anything outside the matter scopes. RSA 3072, software-protected (decision D10); wrap and unwrap only |
| **Cryptoperiod** | **One year**: rotated automatically every 365 days (NIST SP 800-57 Part 1 Rev. 5 gives key-wrapping keys a cryptoperiod of up to two years). The encryption scopes follow the newest version by themselves (versionless key address); a rotation re-wraps, it doesn't re-encrypt the data |
| Expiry | Every version expires two years after creation, with a notification 30 days before; rotation keeps a valid version in place long before that |
| Double encryption | Infrastructure encryption on every matter account (a second, platform-key layer) |
| Who | Pipeline identities: Key Vault Crypto Officer, by pull request. Azure Storage (the account's own identity): wrap and unwrap only. The owner: Crypto Officer just in time (PIM, 4 hours, reason, multi-factor authentication) |
| Destruction | A matter's key is deleted only by its disposition PR, behind the owner's manual verification (crypto-shredding: every copy becomes unreadable); purge protection keeps it recoverable for 90 days, then Azure purges it |
| Policy | The compliance initiatives check "rotation within 365 days" (parameter set to this standard, 2026-10-18) and "keys have an expiration date" |

## 5. Related controls

{{control:SC-8}}

{{control:SC-12}}

{{control:SC-13}}

{{control:SC-28}}
