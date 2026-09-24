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
