# Tabletop exercise 2026-10-15: "Wrong matter"

> **EXERCISE - not a real incident.** First annual tabletop under PLAN-IR section 5. No real client, data or person is involved; DW Security Services, LLC is fictional (ISMS-SCOPE).

| | |
|---|---|
| Date | 2026-10-15 |
| Participants | System owner (all roles), facilitated by the assistant |
| Scenario | Cross-matter exposure on the stage 07 review platform, six months after go-live |
| Plan tested | PLAN-IR (approved the same day): severity, containment playbook C, breach determination, notification duties, evidence handling |
| Risks exercised | R-01 (cross-matter exposure), R-04 (protected data in a production), R-05 (reviewer misuse), R-06 (breach handling) |

## Scenario and responses

**Matters:** 2027-014, a hospital system's malpractice defense (patient
records; the company is the hospital's business associate), with a
production due Friday; 2027-021, a university's Title IX investigation
(student records, under a protective order).

### Inject 1 - Tuesday 09:10: a reviewer sees the wrong documents

A contract reviewer on 2027-014 reports university student-discipline
documents, numbered for 2027-021, in their queue. No alert fired.

| Question | Response | Assessment |
|---|---|---|
| Severity | High | By PLAN-IR this is **SEV1**: student records were confirmed seen by people not authorized for that matter |
| First actions | Revoke all reviewer access; alert project leaders; investigate both matters for scope | Decisive containment, broader than playbook C (affected matters only) - it also stops the hospital matter's work before its deadline; both defensible. Missing: preserve access logs first, open the incident record, instruct the reporter and take their written account |
| Tell anyone outside? | Not until scope is understood | Common pitfall: clocks run from **discovery** (09:10), contracts often allow 24-72 hours; send a preliminary notice on time and supplement it |

### Inject 2 - Tuesday 15:30: scope

Cause: an intake batch for 2027-021 was loaded under the wrong matter ID (a
typo), placing 1,840 documents in 2027-014's workspace. Three reviewers
opened 212 of them; one downloaded 15 to a laptop. Six are counseling notes
from the university's student health center. One misfiled document is
tagged responsive for Friday's production.

| Question | Response | Assessment |
|---|---|---|
| Breach? Which rules, whose data? | A breach of the data, though not external | Correct: unauthorized disclosure counts even internally. The data is the **university's** (its students'); **FERPA** applies - the counseling notes too, since a university's records of its own students are FERPA records, not HIPAA. The hospital's data was not exposed, so HIPAA is not triggered |
| Notify whom, when? | Each client's project leaders and the three reviewers, immediately | Timing right. The university must be notified; the hospital told of the delay **without any detail of the university's documents** (that would be a second disclosure). Instructing the reviewers is containment, not notification |
| Friday's production | Request an extension; claw back the misloaded documents | Extension right, requested **through the hospital's counsel**. Not yet produced, so it is removal from the workspace and production set and re-QC; a clawback applies once produced |
| The 15 downloads | Have them deleted immediately | Right end state; first log which files (hashes), then obtain a **signed destruction certification** - the evidence the university will need |

### Inject 3 - Wednesday 10:00: the client's demands

The university's counsel asks for the list of the 212 documents and who
opened each, and written confirmation that the misloaded copies are gone;
its protective order requires notice within two business days of discovery.
A conflicts check finds one of the three reviewers also works for a firm
opposing the university in another case.

| Question | Response | Assessment |
|---|---|---|
| What to provide | Exactly what was asked, nothing more | Correct (minimum necessary); never anything about other clients or matters |
| Does the order's deadline matter? | Yes | Binding and shortest: Thursday. Met by Tuesday's notice - but known only because counsel mentioned it |
| The conflicted reviewer | Unsure | Remove from both matters at once; tell the university's counsel (who will want a sworn declaration); ethical wall; the court may need notice under the order |
| One preventive change | Intake review of some kind | Yes: verification of the matter ID against the client's manifest (or a second person), with data held in quarantine until verified |

## Findings and actions

| # | Finding | Action | Where |
|---|---|---|---|
| F1 | Waiting for full scope risks missing notice deadlines | "Notify on time, supplement later" made a rule | PLAN-IR section 3 (this PR) |
| F2 | First 30 minutes lacked evidence preservation | Preserve logs, open the record and take the reporter's account first | PLAN-IR playbook C (this PR) |
| F3 | Notifying one client can disclose another's data | Each client hears only about its own data | PLAN-IR section 3 (this PR) |
| F4 | Deletion alone proves nothing | Log the files, then a signed destruction certification | PLAN-IR playbook C (this PR) |
| F5 | One typo misfiled 1,840 documents | Intake verification against the client's manifest; quarantine until verified | Stage 07 requirement; risk R-01 |
| F6 | A reviewer could download documents | Downloads off by default; export granted per matter | Stage 07 requirement; risk R-05 |
| F7 | The protective order's deadline was known only by chance | Record each matter's notification terms at intake (order, contract, business associate agreement) | PLAN-IR preparation (this PR); stage 07 matter register |
| F8 | A reviewer with a conflict had access | Conflicts check before any assignment; ethical walls | PLAN-IR playbook C (this PR); stage 07 requirement; risk R-05 |

Lessons-learned review: completed in this record. Next exercise: by
2027-10-15, a different scenario (suggested: ransomware, risk R-26).
