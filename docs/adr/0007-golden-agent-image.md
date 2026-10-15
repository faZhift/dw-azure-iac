# ADR-0007: A golden agent image, built and scanned by pull request

| | |
|---|---|
| Status | Accepted |
| Date | 2026-10-12 (stage 08e) |
| Area | Supply chain |
| Decided by | System owner |
| Evidence | `images/agent`, [roadmap stage 08e](../roadmap.md#08--pipeline-agents-managed-devops-pools), `scripts/toolchain/versions.env` |

## Context

Every pipeline job installed its tools at start-up: slower, and each job ran
whatever the internet served that minute. Whoever controls the agents'
software controls every deployment.

## Decision

- A **golden image** with the pinned toolchain, built by Packer from
  `scripts/toolchain/versions.env`, stored in an Azure Compute Gallery in
  each region.
- Built **on the owner's PC, as the owner, in the post-merge deploy only** -
  never in a pull-request dry run - because publishing the image is a
  tier-0 act.
- **Trivy** fails the build on any fixable critical vulnerability; the
  software bill of materials and the scan report go to evidence.
- Pools are **pinned to one image version**; rollback is a one-line pull
  request. Rebuilt monthly by pull request with security updates.

## Consequences

- Agents boot ready, and every agent runs a version that was built, scanned
  and approved.
- An image rebuild is a monthly chore, scheduled as a pull request.

## Alternatives considered

- **Install the toolchain on every job, verified by SHA-256:** the previous
  design; secure but slow, and no scan of the whole machine.
- **Microsoft's hosted images:** x86 only, while the subscription's quota
  is ARM64-only; not usable.
