# Risk assessment and treatment methodology

> **Status: approved** by the system owner, 2026-10-15 (phase C5a). Changed only through pull requests; re-approved every year.

This method follows the shape of ISO/IEC 27005 and NIST SP 800-30: identify
what matters, what could go wrong, how likely and how bad it would be, and
what is done about it. The results are the {{link:RISK-REGISTER}}.

## 1. Assets

The assets are the resources in {{link:GEN-INVENTORY}}, grouped by what they
protect: the owner's identity, the pipeline and its identities, Terraform
state, production data, secrets, audit evidence, the network edge, and the
budget. A risk names the asset group it threatens.

## 2. Threats and weaknesses

For each asset group: who or what could cause harm (an attacker, a mistake,
a supplier, an outage) and which weakness it would use. Every open gap in the
control catalog ({{link:GEN-POAM}}) is a known weakness and is linked to the
risks it keeps open.

## 3. Scales and score

Two scales from 1 to 5; the **score is likelihood x impact** (1-25).

| | Likelihood | Impact |
|---|---|---|
| 1 | Rare: not expected in 5 years | Negligible: no data, no outage that matters |
| 2 | Unlikely: could happen within 5 years | Minor: short outage, no regulated data affected |
| 3 | Possible: could happen within a year | Moderate: outage of a day, or internal data exposed |
| 4 | Likely: expected within a year | Major: regulated data exposed or integrity lost; multi-day outage |
| 5 | Almost certain: expected within months | Severe: large regulated-data breach, loss of the environment, legal duties triggered |

Each risk is scored twice: **inherent** (as if no measure existed) and
**residual** (with the measures in place today).

## 4. Risk appetite (owner's decision, 2026-10-15: low)

Applied to the **residual** score:

| Residual score | Decision |
|---|---|
| 1-6 | Accepted; monitored through the normal evidence |
| 7-14 | Accepted only as a recorded **exception**: the gap behind it states the blocker, the cost of fixing it and what would be done, and is revisited at least yearly ({{link:REG-RISK-ACCEPT}}) |
| 15-25 | **Outside appetite**: must be treated further before anything else |

The appetite is low because the environment is designed as if it held
education records, health information and cardholder data. The completeness
check (`compliance/tools/Test-Compliance.ps1`) enforces it on every pull
request: a residual score of 15 or more, or an exception without a recorded
gap, fails the pipeline.

## 5. Treatment options

- **Modify** - add or strengthen controls to lower likelihood or impact (the default).
- **Avoid** - stop the activity (for example, load no real regulated data until its controls exist).
- **Share** - transfer part of the risk (for example, to Microsoft under the shared-responsibility model, {{link:STMT-SHARED-RESP}}).
- **Retain** - accept it, within the appetite above.

## 6. Ownership and review

The system owner owns every risk (one person holds every role; see
{{link:REG-RISK-ACCEPT}}, separation of duties). The register is
re-assessed:

- every year (the check warns 365 days after the last assessment);
- in the same pull request as any significant change - a new resource type,
  a new data type, a new supplier, or a closed or new gap (the check fails if
  a risk cites a gap that no longer exists);
- after any security incident ({{link:PLAN-IR}}).
