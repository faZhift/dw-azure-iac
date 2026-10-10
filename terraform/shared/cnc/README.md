# terraform/shared/cnc — Canada Central shared infrastructure

One of the shared roots (see [../README.md](../README.md)). Touches
**only Canada Central**. First in the Canada Central chain: the pipeline
applies it (when it has changes) before `environments/prod-dr`, the
pre-staged Disaster Recovery copy of prod.

| Resource | Name | Why it's here |
|---|---|---|
| Network Watcher | `rg-iaclab-networkwatcher-cnc` / `NetworkWatcher_canadacentral` | prod-dr has flow logs, which attach to the region's Network Watcher; the monitoring module looks it up at plan time, so it must exist first. Free. |
| Pipeline agents (Managed DevOps Pool) | `rg-iaclab-cicd-cnc`: `mdp-iaclab-cicd-cnc`, `dc-iaclab-cicd-cnc` / `dcp-iaclab-cicd-cnc` (the project is also used by the West US pool), identity `id-iaclab-pipeline-cnc` | Azure VMs that run pipeline jobs and exist only while a job runs (stage 08; module [`agent-pool`](../../modules/agent-pool/README.md)). One per region so an outage in one never stops deployments. |
