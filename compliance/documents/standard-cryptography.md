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
- Purge protection on the prod and prod DR vaults (2026-10-13; irreversible); dev and test off by decision. Soft-delete retention is 7 days, fixed at vault creation - 90 days would need new vaults (GAP-SC-KV-PURGE).
- Customer-managed keys: considered, not adopted (cost and complexity); see
  {{link:REG-RISK-ACCEPT}}.

## 4. Related controls

{{control:SC-8}}

{{control:SC-12}}

{{control:SC-13}}

{{control:SC-28}}
