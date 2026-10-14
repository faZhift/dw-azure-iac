# Who may reach the state accounts over the network (stage 08f, owner
# 2026-10-12). Every request still needs a Microsoft Entra ID identity
# with a data role (no shared keys); this adds WHERE it may come from:
#   - the two agent subnets (each region's Managed DevOps Pool; either
#     pool must reach all three accounts, so both are on every account -
#     through the cross-region Microsoft.Storage.Global service endpoint);
#   - the owner's PC (ADMIN_IP_ADDRESS): tier 0 runs there, and so does
#     every break-glass run;
#   - Azure's trusted services (bypass), e.g. diagnostics and backups.
#
# default_action goes to "Deny" one account at a time (stage 08f PR 6,
# owner 2026-10-14). A day of storage logs showed every real caller is
# covered, but one thing is not documented: whether object replication
# between the three accounts passes a firewall (its calls appear in the
# logs as TrustedAccessSas, Azure's trusted path). So Canada Central goes
# first - its replication touches four of the six policies, two in and two
# out - and is checked blob by blob ("complete" on every source blob) and
# in the logs (no refused write; alert-iaclab-security-denials) before PR 7
# turns the other two. If it fails, this account goes back to "Allow" by PR.

# The owner's public IPv4 address. Set by the pipeline (TF_VAR_admin_ip_address,
# from the Library secret ADMIN_IP_ADDRESS in vg-iaclab-contacts); for a
# local plan, set TF_VAR_admin_ip_address yourself. Never in the repository.
variable "admin_ip_address" {
  description = "The owner's public IPv4 address (the PC agent), admitted through the state accounts' firewall."
  type        = string
  sensitive   = true
}

locals {
  # Per account: primary = stiaclabtfstate<suffix> (North Central US), the
  # replicas by region key (local.state_replicas). The canary first.
  state_firewall_default_action = {
    primary = "Allow"
    wus     = "Allow"
    cnc     = "Deny"
  }

  # Strings, not data sources: planning this root never reads the cicd
  # roots (tier 0) or another region.
  agent_subnet_ids = [
    "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-cicd-wus/providers/Microsoft.Network/virtualNetworks/vnet-iaclab-cicd-wus/subnets/subnet-agents",
    "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-cicd-cnc/providers/Microsoft.Network/virtualNetworks/vnet-iaclab-cicd-cnc/subnets/subnet-agents",
  ]

  admin_ip       = trimspace(var.admin_ip_address)
  admin_ip_valid = nonsensitive(can(regex("^(\\d{1,3}\\.){3}\\d{1,3}$", local.admin_ip)))
}
