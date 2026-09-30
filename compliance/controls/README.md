# The control catalog (the hub)

Every control this environment implements, **once**, keyed by its
**NIST SP 800-53 Rev. 5** identifier. NIST is the hub because NIST
publishes (or others publish against NIST) the crosswalks to every other
framework here. Each control says how *this* environment implements it.
Which framework controls it satisfies comes from **NIST's official
crosswalks** in `compliance/catalogs/` (see that folder's README), not
from these files. The framework-specific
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
| `Evidence` | `repo:<path>`, `doc:<document Id>`, `pipeline:<stage>`, `pr:<n>`, `build:<n>`, `policy:<initiative>`, `url:<https link>` (external documentation). An `Inherited` control must cite Microsoft's own documentation with at least one `url:https://...microsoft.com/...` |
| `Gaps` | Anything short of full compliance: what, why (`Blocker`: `Budget`, `Organizational`, `Planned`, `Technical`), what it would cost, which frameworks require it, and what *would* be done |
| `Mappings` | *Optional.* `@{ <framework Id> = @('<control id>', ...) }` - author mappings **in addition to** the official crosswalk: for a framework with no catalog yet, or a framework control the crosswalk leaves unmapped (e.g. ISO/IEC 27001:2022 6.3, A.7.6, A.8.34) |
| `MappingSource` | Required with `Mappings`: why the author mapping is sound |

Rules the completeness check (`compliance/tools/Test-Compliance.ps1`)
enforces on every PR: valid fields; `Implemented`/`Inherited` controls
have evidence; anything else has a gap or a rationale; every evidence
reference resolves; every Terraform resource type is mapped in
`compliance/resource-map.psd1`; every `Id` is an active NIST SP 800-53
Rev. 5 control or enhancement; every `Mappings` target exists in that
framework's catalog.

**How a framework control's status is computed** (owner's rules,
2026-09-29) from the catalog controls NIST maps to it:

| Catalog controls it maps to | Framework control |
|---|---|
| none assessed | Not assessed |
| all Implemented | Implemented |
| all Inherited | Inherited (the site shows the Microsoft documentation) |
| Implemented and Inherited | Implemented |
| Not applicable plus others | Not applicable ignored; the others decide |
| all Not applicable | Not applicable |
| all Risk accepted | Risk accepted |
| any other mix with something implemented | Partially implemented |
| Planned and Risk accepted only | Planned |
| **any mapped 800-53 control not yet assessed** | **at most Partially implemented** (strict) |

Matching against the crosswalks is **exact**: a framework control mapped
to the enhancement `AC-2(3)` is not credited by the base control `AC-2`.
To get credit, add the enhancement here as its own entry.
