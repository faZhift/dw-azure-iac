# images/agent — the golden pipeline-agent image (stage 08e)

Every Managed DevOps Pools agent boots from this image: Canonical's
**Ubuntu 24.04 LTS for ARM64**, with security updates applied and the
pipeline's pinned toolchain (Terraform, PowerShell 7, the Azure CLI,
Checkov, and since 1.0.2 Node.js) already installed in `/opt/iaclab`. Roadmap: stage 08e in
[docs/roadmap.md](../../docs/roadmap.md).

## Why an image of our own (owner, 2026-10-09 and 2026-10-12)

- **Supply chain:** agents run software that was built, scanned and
  approved once, instead of downloading tools at the start of every job.
- **Baseline configuration** (NIST 800-53 CM-2): one versioned, documented
  image; changing it is a pull request.
- **Speed:** no install step on a job (the toolchain step finds every
  baked version current and skips the downloads).

## Tier 0: who may build it

Whoever publishes the image controls every pipeline agent. So the image is
built only by the deploy pipeline's **Build agent image (tier 0)** stage,
on the owner's PC agent, signed in as the owner, behind the production
approval - never on a pool, never as a pipeline identity, never in a pull
request's dry run (which only runs `packer fmt` and `packer validate`).

## What a build does

| Step | Where | What |
|---|---|---|
| 1 | PC agent | Installs Packer and its Azure plugin, pinned and hash-checked (`scripts/toolchain/install-packer.ps1`, `versions.env`) |
| 2 | PC agent | Skips everything if `AGENT_IMAGE_VERSION` already exists in `gal_iaclab_cicd_cnc` |
| 3 | PC agent | Resolves the newest Canonical `server-arm64` image version (recorded, so the build is reproducible) |
| 4 | Azure | Packer creates a temporary `Standard_B2ps_v2` VM in `rg-iaclab-cicd-cnc` (SSH open only to the owner's PC, `ADMIN_IP_ADDRESS`) |
| 5 | Build VM | [`provision.sh`](provision.sh): security updates (`apt full-upgrade`); the toolchain via the same `install-toolchain.sh` the pools use, into `/opt/iaclab` |
| 6 | Build VM | **Trivy** (pinned, hash-checked): the full vulnerability report and the software bill of materials (SBOM, CycloneDX), then the gate - **a critical vulnerability with a fix available fails the build**, and nothing is published |
| 7 | Build VM | Generalizes the VM (`waagent -deprovision+user`); Packer publishes the version to Canada Central's gallery, with a replica in West US, and deletes the temporary resources |
| 8 | Pipeline | The SBOM and report become the `agent-image-evidence` artifact; Publish Evidence stores them in both immutable evidence accounts under `agent-image/<version>/` |
| 9 | Terraform | `shared/cicd-wus` copies the version into West US's own gallery, from its West US replica (Azure copies only from a replica in the target region); both pools are pinned to it (applies wait for the build) |

## Monthly rebuild (owner, 2026-10-12)

Once a month - and whenever a tool in `versions.env` changes - a pull
request bumps `AGENT_IMAGE_VERSION` (`1.0.0` → `1.0.1`). Its deploy builds
the version, the pools move to it after the approvals, and the evidence
snapshot holds its SBOM and scan. The pools never run Canonical's "latest"
any more, so this rebuild is how agents get patched.

**Rollback:** a pull request setting `AGENT_IMAGE_VERSION` back to a version
that still exists in Canada Central's gallery. Nothing is rebuilt (it
exists); West US copies it again if needed - which works for `1.0.1` and
later, built with a West US replica. `1.0.0` has none: it can roll back
Canada Central's pool only.

A tool changed without a new image still works: the toolchain step sees
the baked version is stale and installs the new one under the agent's
tools folder, as before the image existed - slower, never wrong.

## Versions

| Version | Built | What changed |
|---|---|---|
| 1.0.0 | stage 08e PR 2 (2026-10-11) | First image, no West US replica (retired 2026-10-14) |
| 1.0.1 | 2026-10-12 | Built with a West US replica (rollback target) |
| 1.0.2 | on its deploy | Node.js 24 LTS for stage 07 (the review app's build, tests and database step), and the month's security updates |

## Cost

About $0.03 per build (a half-hour of `Standard_B2ps_v2`), and a few cents
a month per image version per region for its stored snapshot. Old versions
are kept for rollback; when more than a few accumulate, a pull request adds
them to `retired_image_versions` in the region's root
(`terraform/shared/cicd-<region>/main.tf`) and its deploy deletes them - never
by hand. A precondition refuses the version a pool runs. Retired so far:
`1.0.0` in Canada Central (2026-10-14).

## Not yet (later stages)

- CIS benchmark hardening (its official tool needs an Ubuntu Pro token).
- Building in West US when Canada Central is down: today the image builds
  only in Canada Central; the pools keep running their current version
  through an outage, only a new build waits.
