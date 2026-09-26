# terraform/shared/cnc — Canada Central shared infrastructure

One of the four shared roots (see [../README.md](../README.md)). Touches
**only Canada Central**. First in the Canada Central chain: the pipeline
applies it (when it has changes) before `environments/prod-dr`, the
pre-staged Disaster Recovery copy of prod.

| Resource | Name | Why it's here |
|---|---|---|
| Network Watcher | `rg-iaclab-networkwatcher-cnc` / `NetworkWatcher_canadacentral` | prod-dr has flow logs, which attach to the region's Network Watcher; the monitoring module looks it up at plan time, so it must exist first. Free. |
