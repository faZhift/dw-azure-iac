# terraform/shared/sqlalias — prod's fixed database address

One of the shared roots (see [../README.md](../README.md)). It holds
**one thing**: the Azure SQL **DNS alias** `sqlalias-iaclab-prod`, and
which server it points at. Stage 06b (decided 2026-09-27).

Clients, and prod's `sql-connection-string` secret in both prod's and
prod DR's Key Vault, connect to:

```
sqlalias-iaclab-prod.database.windows.net
```

| Normal | After a failover |
|---|---|
| alias → `sql-iaclab-prod-wus` (West US) | alias → `sql-iaclab-prod-cnc` (Canada Central) |

The alias keeps Azure SQL's TLS (Transport Layer Security) certificate
valid, because it ends in `.database.windows.net`, and it costs nothing.
Microsoft documents this exact use: after a geo-restore into another
region, re-point the alias and clients reconnect to the same name.

## The switch

`point_prod_alias_at_dr_server` in `main.tf`'s `locals`, changed **only
by pull request**:

| Change | What the apply does |
|---|---|
| First apply | Creates the alias on prod's server (`PUT`) |
| `false` → `true` (**failover**) | The DR server **acquires** the alias from prod's server |
| `true` → `false` (**failback**) | Prod's server acquires it back |

Clients see a move within about 2 minutes. Never flip it for a drill:
real clients would follow it to the drill's copy. A drill (stage 06c)
uses its own alias, `sqlalias-iaclab-drill`.

## Why its own root, and why `azapi_resource_action`

- **Terraform has no resource that moves an alias.** Azure moves one with
  an "acquire" call made on the new server.
- **A normal resource would break after a failover.** Terraform re-reads
  every resource on each plan. Once the alias has moved, a normal
  `azurerm_mssql_server_dns_alias` under the West US server would look
  deleted, and Terraform would try to recreate it (the name is taken).
  Reading it would also need West US to be up.
- **`azapi_resource_action` never reads back.** It calls Azure only when
  it's created or changed, or, with `when = "destroy"`, when it's
  removed. The failback is exactly that: a destroy-time action created
  together with the failover action, which fires when the switch goes
  back to `false`.
- **So planning this root contacts no region.** The failover PR can run
  while West US is down; the failback PR while Canada Central is down.
  It's its own pipeline chain (Plan / Apply Shared SQL Alias, behind the
  `production` approval), included in **DR only** runs.

**The trade-off:** Terraform can't notice if the alias is moved by hand.
Where it really points is visible only through DNS (Domain Name System):

```powershell
nslookup sqlalias-iaclab-prod.database.windows.net
# "Aliases:" lists sql-iaclab-prod-wus.database.windows.net (normal)
# or sql-iaclab-prod-cnc.database.windows.net (failed over)
```

## Things to know

- **Deleting a server deletes the aliases pointing at it.** Never delete
  `sql-iaclab-prod-wus` while the alias points there unless you mean to
  lose the name.
- **Unknown until a real outage:** whether "acquire" works while the
  *old* server's region is unreachable. Microsoft doesn't say. A drill
  can't answer it, because the drill never moves the real alias.
- **Removing this root doesn't delete the alias** (the actions have
  nothing to undo on destroy except the failback). Delete it through a
  PR with a `DELETE` action if that's ever needed.
- **No diagnostic settings:** an alias has no log categories. Creating
  or moving one appears in the subscription Activity Log, which goes to
  `log-iaclab-platform-wus`.

## Local plan (read-only)

```powershell
cd terraform/shared/sqlalias
terraform init -reconfigure `
  -backend-config="resource_group_name=rg-iaclab-tfstate" `
  -backend-config="storage_account_name=stiaclabtfstated4zp8b" `
  -backend-config="container_name=tfstate" `
  -backend-config="key=shared-sqlalias.tfstate"
terraform plan -lock=false
```
