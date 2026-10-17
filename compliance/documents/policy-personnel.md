# Personnel security and awareness training

> **Status: populated** with the owner's attestations (one person holds every role); stage 07 adds contract reviewers. Changed only through pull requests.

## Owner attestations (one person holds every role)
| Item | Evidence | Status |
|---|---|---|
| Background screening | ETSU student enrolment (owner attestation, 2026-10-14). No employment background check - GAP-PS-SCREENING | Partial |
| Annual security awareness training | ETSU annual information security awareness training, completed 2026-10-10 (owner attestation, 2026-10-14); next due by 2027-10-10 | Done |
| Role-specific training (HIPAA, FERPA, PCI DSS) | **Not taken in the lab** (owner's decision, 2026-10-17). The lab holds no real health records, education records or card data, and the owner holds those roles only in the simulation ({{link:STMT-REAL-SIMULATED}}). The requirement below applies to every employee of the company | Not taken (lab) |
| Confidentiality / acceptable use acknowledgement | {{link:POL-AUP}} approved and acknowledged by the owner 2026-10-15; next acknowledgement by 2027-10-15 | Done |

## Role-specific training (company requirement)

Every employee whose role gives access to a regulated data type completes
that type's training, and provides the completion certificate, **before
first access and every year after**:

| Data type | Roles | Training |
|---|---|---|
| Protected health information (HIPAA) | Everyone with access to a matter holding health records: reviewers, processing analysts, project managers, support | HIPAA Privacy and Security Rule training, for example the free modules listed by the HHS Office for Civil Rights |
| Education records (FERPA) | Everyone with access to a matter holding student records | FERPA training, for example the US Department of Education's free FERPA 101 modules (Student Privacy Policy Office) |
| Cardholder data (PCI DSS) | Everyone who could see card data in a matter, and the platform engineers | PCI DSS security awareness, for example the PCI Security Standards Council's course |

The certificate (course, date, name) is recorded here by pull request. A
person without a current certificate is not assigned to a matter holding
that data type, and the matter's access review checks it.

