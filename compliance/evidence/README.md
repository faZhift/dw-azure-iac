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
| `2026-10-14-etsu-mfa-prompt-redacted.jpg` | ETSU's Microsoft Entra sign-in asking for Microsoft Authenticator approval with number matching; the "Don't ask again for 60 days" option. The account name is blacked out; no image metadata (checked 2026-10-14). | IA-2 |
