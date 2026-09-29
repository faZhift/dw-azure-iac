# The control catalog (the hub)

Every control this environment implements, **once**, keyed by its
**NIST SP 800-53 Rev. 5** identifier. NIST is the hub because NIST
publishes (or others publish against NIST) the crosswalks to every other
framework here. Each control says how *this* environment implements it,
and `Mappings` points outward to the matching controls in the other
frameworks (`compliance/frameworks.psd1`). The framework-specific
documents (the ISO Statement of Applicability, the SOC 2 matrix, the NIST
system security plan, ...) are generated from these files, so a control
is written once and appears in every framework it satisfies.

One file per group of NIST families. Every entry:

| Field | Meaning |
|---|---|
| `Id`, `Title` | NIST SP 800-53 Rev. 5 control ID and title (public domain) |
| `Status` | `Implemented`, `Partially implemented`, `Planned`, `Risk accepted`, `Inherited`, `Not applicable` |
| `Responsibility` | `Customer` (this environment), `Shared`, `Inherited` (Microsoft / ETSU) |
| `Implementation` | How it's done here - true today, updated in the same PR as the change |
| `Evidence` | `repo:<path>`, `doc:<document Id>`, `pipeline:<stage>`, `pr:<n>`, `build:<n>`, `policy:<initiative>` |
| `Gaps` | Anything short of full compliance: what, why (`Blocker`: `Budget`, `Organizational`, `Planned`, `Technical`), what it would cost, which frameworks require it, and what *would* be done |
| `Mappings` | `@{ <framework Id> = @('<control id>', ...) }` |
| `MappingSource` | Where the mappings came from - author judgement until replaced by official crosswalks (phase C1c) |

Rules the completeness check (`compliance/tools/Test-Compliance.ps1`)
enforces on every PR: valid fields; `Implemented`/`Inherited` controls
have evidence; anything else has a gap or a rationale; every evidence
reference resolves; every Terraform resource type is mapped in
`compliance/resource-map.psd1`.
