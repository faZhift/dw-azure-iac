# Destruction certificates

> **Status: populated.** It changes only through pull requests: a
> certificate is added by the PR after a disposition, in two parts, and
> never edited afterwards. Started 2026-10-26 (stage 07, PR 07-10b).

A destruction certificate records that a matter's data was destroyed by
the defined process ({{link:STD-RETENTION}}, "Disposition"; design of
stage 07, section 6.4), with the evidence a client or auditor can check.
It lists no document content. It is issued in **two parts**:

1. **Data destroyed:** the matter's container is deleted and gone from
   soft delete (7 days), its encryption scope disabled and its key
   deleted. From the key's deletion, no copy of the matter can be read:
   not the soft-deleted container, not the geo-redundant secondary, not a
   backup (crypto-shredding).
2. **Key purged:** the key is gone from the vault's soft delete (purge
   protection: 90 days, not even the owner can purge it sooner).

Each part names the pull request, the pipeline run, the nightly check
that confirmed it, and the SHA-256 of the deletion log records, exported
by `scripts/Export-DeletionRecords.ps1` and kept in `compliance/evidence/`.
The roles in SOD-08 ({{link:ORG-ROLES}}): general counsel confirms no
hold applies (here, the hold-release PR); platform engineering deletes
(the pipeline); security checks this certificate (the owner, reviewing
the PR that adds it).

## DW-CERT-0001: dev canary `dw-2026-9001`

### Part 1 - data destroyed (issued 2026-10-26)

| | |
|---|---|
| Matter | `dw-2026-9001`, the dev canary: an internal, synthetic matter with two test documents, created to prove holds and disposition (register `terraform/environments/dev-matters.json`, status `disposed`) |
| Client | None (internal canary); the certificate goes to the platform's own record |
| Data classes | `public` only: no personal, health, education or card data |
| Where it was | Container `matter-dw-2026-9001` in `stiaclabmatterdevwus` (dev, West US, geo-redundant), encrypted by scope `matterdw20269001` with key `key-matter-dw-2026-9001` in `kv-iaclab-keys-dev-wus` |
| Legal hold | Placed by PR 150 (stage 07-5), proven on every deploy from PR 152 (Azure refused every overwrite); released by **PR 153** (deploy #20261018.14, 2026-10-18 21:38 UTC) |
| Deletion | **PR 154** (stage 07-6c), deploy **#20261018.16**, after both manual verifications for the lifted delete lock |
| Deleted, UTC | Lock lifted 2026-10-19 00:53:33; container deleted 00:55:26; scope disabled 00:55:26; key deleted 00:55:28 - all by `id-iaclab-pipeline-wus` |
| Database rows | None to purge: the matter was disposed before the review database existed (migration 001, PR 161, 2026-10-20) |
| Soft delete ended | 2026-10-26 00:55 UTC (deletion + 7 days). Read back 2026-10-26 03:10 UTC: the container no longer appears in the account's listing with `--include-deleted` |
| Confirmed by | Read back from Azure 2026-10-26 04:31 UTC: the container is absent from the account's listing with `--include-deleted`, and scope `matterdw20269001` is `Disabled`. The last nightly before the expiry, #20261025.9 ("Closed matters are gone"), reported the scope disabled and the key deleted, with Azure's purge date. That job re-checks every disposed matter every night and fails the run if any part comes back |
| Lock restored | PR 155, deploy #20261019.2 |
| Backups | None: matter storage has no backup copy beyond its geo-redundant secondary, which the deletion and the key's deletion cover |

**Deletion log records** (`compliance/evidence/2026-10-26-dw-2026-9001-deletion-records.json`,
SHA-256 `b6af462a93e56ffc86891ba1bbf4194efff46f29e74fd2d7c752f26820cd7a76`;
exported 2026-10-26 from the platform workspace's Activity Log and dev's
workspace, window 2026-10-19 00:50-01:00 UTC; dev's workspace keeps 30
days, so this file is now the lasting copy):

| Time (UTC) | Source | Operation | Status | SHA-256 of the record |
|---|---|---|---|---|
| 2026-10-19T00:53:33.2376794Z | Activity Log | `MICROSOFT.AUTHORIZATION/LOCKS/DELETE` | Success | `d7a7159b296736cea019b891dd93a69767075b8b7f8f12d89801f710c2ff9ef6` |
| 2026-10-19T00:55:26.2588118Z | Storage blob log | `DeleteContainer` | 202 | `28dad9e7a1a720d0736feca3fa5a0e75787adba070a448cb07e3ec87fd768b7c` |
| 2026-10-19T00:55:26.3472544Z | Activity Log | `MICROSOFT.STORAGE/STORAGEACCOUNTS/BLOBSERVICES/CONTAINERS/DELETE` | Success | `1e91ab4af7e360dfb1f3e0ee39547de18b2f859bd30e0a0d07bc9fabc5750691` |
| 2026-10-19T00:55:26.9038501Z | Activity Log | `MICROSOFT.STORAGE/STORAGEACCOUNTS/ENCRYPTIONSCOPES/WRITE` (disabled) | Success | `071d393e4c8742327b547ea51a031e29b05651ad852dfea936687642d621ce00` |
| 2026-10-19T00:55:28.4844463Z | Key Vault audit event | `KeyDelete` | 200 | `2ff6175f780978c626dfa230620c46ac4fb7a8bbba54f3b3b0c5a21030b5995e` |

Each record's hash is the SHA-256 of its compact JSON as the script
writes it. Running the script again over the same window, while the
records are retained, gives the same record hashes.

### Part 2 - key purged (due on or after 2027-01-17)

Azure purges `key-matter-dw-2026-9001` on **2027-01-17T00:55:28Z**
(scheduled purge date read by the nightly check). Part 2 is added by the
first PR after a nightly run reports `purged key key-matter-dw-2026-9001`,
citing that run.
