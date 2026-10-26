# Owner-supplied evidence

Artifacts the owner provides that no tool can generate - screenshots of
another organization's settings, certificates, signed statements. Each
file is named `<date>-<what>.<ext>`, is cited by a control in
`compliance/controls/` (`repo:compliance/evidence/...`), and is checked
before it is added: **no personal data** (email addresses, phone numbers,
the owner's IP address are blacked out, and image metadata is checked for
names and locations).

| File | Shows | Cited by |
|---|---|---|
| `2026-10-26-dw-2026-9001-deletion-records.json` | The dev canary's five deletion log records (lock lifted, container deleted, scope disabled, key deleted), exported by `scripts/Export-DeletionRecords.ps1` with each record's SHA-256; caller object IDs only, no IP addresses, subscription ID removed. Generated, not owner-supplied: kept here because dev's workspace keeps logs for 30 days. | MP-6 (REG-DISPOSITION, DW-CERT-0001) |
| `2026-10-14-etsu-mfa-prompt-redacted.jpg` | ETSU's Microsoft Entra sign-in asking for Microsoft Authenticator approval with number matching; the "Don't ask again for 60 days" option. The account name is blacked out; no image metadata (checked 2026-10-14). | IA-2 |
