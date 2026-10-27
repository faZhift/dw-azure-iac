# networking module

Two VNets (Virtual Networks) per environment, peered directly to each
other:

- **DMZ (Demilitarized Zone)** — one subnet, faces the internet. Nothing
  else lives here.
- **internal** — two subnets, `subnet-app` and `subnet-data`. Holds
  everything that shouldn't be internet-facing.

## Why two VNets instead of a hub-spoke chain

The DMZ is the riskiest thing in this design — it's reachable from the
internet, so it's the thing most likely to get compromised first. Giving
it its own VNet (rather than making it just another subnet inside
`internal`) means a total misconfiguration of its Network Security
Group (NSG) still can't hand an attacker a *routing path* to anything
else — there's no peering link to exploit if one was never created.
That's a structural guarantee, not a rule-enforced one.

We deliberately did **not** build a three-VNet hub-spoke chain
(DMZ → spoke → hub) even though that's the more "textbook" enterprise
pattern. Reason: VNet peering is non-transitive — DMZ peered to a spoke,
and that spoke peered to a hub, does **not** let DMZ reach the hub. Real
transitive routing needs a Network Virtual Appliance (NVA) or Azure
Firewall sitting in the middle, plus User Defined Routes (UDRs) plus
`allow_forwarded_traffic` enabled on both peering links — real recurring
cost (~$900/month for Azure Firewall, or a VM (Virtual Machine) you
patch yourself for an NVA) for a lab that doesn't need it yet. Two
directly-peered VNets sidesteps the whole problem: DMZ and internal talk
to each other directly, no transitive hop involved.

## Why NSGs, not a firewall, for now

Cost. A firewall/NVA gives you actual packet inspection and can block
*malicious* traffic on an allowed port, not just enforce "which port."
NSGs only do the latter — they're a port/address allow-list, not content
inspection. That's a real, honest limitation of this stage. It's the
right tradeoff for a lab subscription; it would not be the right
tradeoff for a real production DMZ handling real traffic.

## The NSG design, and the trap it avoids

Every NSG here has, at minimum: one specific `Allow` rule for the exact
traffic that should be permitted, and one `DenyAll` rule (priority 4096)
for everything else. The `DenyAll` rules are not decorative. **Azure
gives every NSG a default rule, `AllowVnetInBound`/`AllowVnetOutBound`
at priority 65000, that permits all traffic between peered VNets.**
Once DMZ and internal are peered, that default rule alone would let DMZ
reach both the App *and* Data subnets on every port — completely
undermining the tiering this module exists to build. The explicit
`DenyAll` rules (at a lower priority number, meaning they're evaluated
*before* the permissive default) are what actually makes tiering real,
not the specific `Allow` rules alone.

Traffic flow enforced:

```
Internet --443--> DMZ --app_port--> App --db_port--> Data
```

Nothing skips a tier. DMZ cannot reach Data directly (blocked at Data's
own inbound `DenyAll`, independent of whatever DMZ's rules do — see
"why two NSG layers matter" below). Data has no outbound rule at all,
including to the internet — return traffic on connections App initiated
is still permitted, because NSGs are stateful.

**Why the redundancy matters:** DMZ → Data isn't blocked by one rule,
it's blocked by two independent ones (DMZ's own outbound `DenyAll`,
*and* Data's inbound `DenyAll` only permitting the App subnet). A single
misconfigured NSG doesn't collapse the boundary — both would have to be
wrong at once.

## The data tier: Azure SQL (stage 05)

`db_port` is **1433**, SQL Server's port (it was 5432, PostgreSQL's,
before the database choice was made). Stage 05 added three things here
for the SQL server in the database module:

- **`Microsoft.Sql` service endpoint on `subnet-app`.** Traffic from the
  subnet to Azure SQL travels over Azure's own network and carries the
  subnet's identity, which the SQL server's `allow-subnet-app` rule
  admits. Free.
- **`AllowSqlServiceOutbound` on `nsg-app-<env>`** (outbound, priority
  110): `subnet-app` -> the `Sql.WestUS` service tag, ports 1433 and
  11000-11999. Without it, App's `DenyAllOutbound` would block the
  database. The second range is SQL's default **Redirect** policy:
  inside Azure, after the gateway login on 1433 the client is handed to
  the database's own node on a port in that range (found in the first
  app drill, #20261025.16, 2026-10-25). A private endpoint (prod) needs
  only 1433. A service tag is
  Azure's own, automatically maintained list of a service's addresses in
  a region, so the rule stays correct as those addresses change. Regional
  tags spell the region differently from `location` (`WestUS`, not
  `westus`), so `main.tf` maps them - only for regions this project uses
  (West US, and Canada Central for stage 06); any other fails the plan
  rather than producing a wrong tag.
- **`private_endpoint_network_policies = "Enabled"` on `subnet-data`.**
  By default Azure ignores NSGs for private endpoint traffic. This makes
  `nsg-data` apply to the private endpoints that will live in
  `subnet-data` (prod's SQL private endpoint, stage 07), so
  `AllowFromAppOnDbPort` and `DenyAllInbound` keep meaning what they say.

Until stage 07, App reaches the database through the public endpoint
(`AllowSqlServiceOutbound`); `AllowDataTierOutbound` and
`AllowFromAppOnDbPort` (App → `subnet-data` on 1433) are for the private
endpoint that replaces it in prod.

## Adding a firewall/NVA later, without restructuring this

1. Deploy the firewall/NVA into its own subnet.
2. Add a route table to DMZ's subnet: destination = internal VNet's
   address range, next hop = the firewall's private IP (next hop type
   "Virtual appliance").
3. Mirror that with a route table on the App/Data subnets, pointing
   back through the firewall.
4. Flip `allow_forwarded_traffic = true` on both
   `azurerm_virtual_network_peering` resources in `main.tf` — traffic
   arriving via the firewall is *forwarded*, not sourced directly from
   the peer's own address range, and peering silently drops forwarded
   traffic unless this is explicitly allowed.

The peering relationship itself never changes — this is an additive
change, not a redesign.

## Known gap: no egress path for the App/DMZ tiers

Right now, DMZ and App can't reach the internet for anything (OS
updates, package installs) — outbound is limited to exactly the next
tier down. That's fine while this stage only builds networking with no
compute in it yet. Once actual VMs land in these subnets, expect to
revisit this — likely a NAT Gateway with a narrow, logged allow-list,
not a blanket internet-outbound rule.

## App Service integration (stage 07)

Two inputs, both off by default (dev and test unchanged), on in prod and
prod-dr from PR 07-7a:

| Input | Effect |
|---|---|
| `app_service_integration = true` | `subnet-app` is **delegated to `Microsoft.Web/serverFarms`** (the review app's virtual network integration: its outbound traffic leaves from this subnet) and gains the **`Microsoft.Storage.Global`** service endpoint beside `Microsoft.Sql`, so the matter account's firewall can admit the subnet from either region |
| `app_storage_outbound = { name, service_tag }` | One more outbound rule on `nsg-app-<env>`: subnet-app to Azure Storage on 443 by service tag. Prod: `AllowStorageOutbound` to `Storage.WestUS` (the matter account); prod-dr: `AllowStorageSecondaryOutbound` to `Storage.EastUS` (that account's read-only secondary, West US's pair) |
| `app_evidence_outbound = { name, service_tag }` | Showcase S-4a: a second Storage rule (priority 130) for the review app's read of its region's `public-showcase` container, where `app_storage_outbound` doesn't cover that region. Prod-dr only: `AllowEvidenceStorageOutbound` to `Storage.CanadaCentral` (`stiaclabevidencecnc`); prod's `Storage.WestUS` rule already covers `stiaclabevidencewus` |

This closes the egress gap for the app without a NAT gateway: deny-all
outbound stays, and the integrated app reaches only SQL (the private
endpoint in `subnet-data`, or the `Sql.<region>` tag) and Storage.
Managed identity tokens come from App Service's local endpoint, not the
VNet - to be confirmed on production's first deploy (PR 07-8; fallback
an `AzureActiveDirectory` 443 rule).
