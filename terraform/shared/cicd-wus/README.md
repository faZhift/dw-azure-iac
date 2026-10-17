# terraform/shared/cicd-wus — tier 0: West US's pipeline runners

One of the shared roots (see [../README.md](../README.md)). Holds West US's
**Managed DevOps Pool** `mdp-iaclab-cicd-wus`, the pipeline identity
`id-iaclab-pipeline-wus` (its Dev Center project is Canada Central's, passed as an ID string) - all through module
[`agent-pool`](../../modules/agent-pool/README.md). Roadmap: stage 08 in
[docs/roadmap.md](../../../docs/roadmap.md).

**Stage 07 workload identities** (`workload-identities.tf`, PR 07-4,
owner 2026-10-17): `id-iaclab-review-prod-wus`, `id-iaclab-matter-dev-wus` and `id-iaclab-matter-prod-wus`, each in the resource group of the environment
it serves, with a CanNotDelete lock. They are here, not in the
environments' roots, because the pipeline identities can neither create
nor attach user-assigned identities; and not in `shared/identity`, which
reads no region. Their roles are granted in `shared/identity` by object
ID string (PR 07-4b).

## Why tier 0 (owner, 2026-10-11, stage 08d)

The identity that deploys must not be able to change **who it is** or
**where it runs**. The pipeline identities' role,
`role-iaclab-pipeline-deployer` (in [`../identity`](../identity/README.md)),
excludes writing managed identities, their federated credentials, pools
and Dev Centers. So this root, like `shared/identity`, runs only on the
owner's PC agent (`local-pc`), signed in as the owner, behind the production
approval gate. A `check` block warns if it is ever planned as the
pipeline identity.

Its own root per region, not part of `shared/identity`: `shared/identity`
reads no region, so no outage ever blocks a permissions change. This root
reads only West US, and its state lives in West US's home
(`tfstate-wus`, key `shared-cicd-wus.tfstate`).

## History

Until stage 08d these resources were in `terraform/shared/wus`. The move
changed nothing in Azure: `shared/wus` forgot them (`removed`,
`destroy = false`) and this root imported the same resources (`import`
blocks in `main.tf`).
