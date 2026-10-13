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
# default_action is "Allow" for now: the rules are written and visible,
# but change nothing until a day of storage logs has shown every real
# caller is covered - then a later pull request turns it to "Deny" (the
# state accounts last of all). Object replication between the three
# accounts is checked then too: its calls appear in the logs from Azure's
# own addresses, and whether the firewall exempts them is not documented.

# The owner's public IPv4 address. Set by the pipeline (TF_VAR_admin_ip_address,
# from the Library secret ADMIN_IP_ADDRESS in vg-iaclab-contacts); for a
# local plan, set TF_VAR_admin_ip_address yourself. Never in the repository.
variable "admin_ip_address" {
  description = "The owner's public IPv4 address (the PC agent), admitted through the state accounts' firewall."
  type        = string
  sensitive   = true
}

locals {
  # "Allow" until the observation day is done (stage 08f).
  state_firewall_default_action = "Allow"

  # Strings, not data sources: planning this root never reads the cicd
  # roots (tier 0) or another region.
  agent_subnet_ids = [
    "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-cicd-wus/providers/Microsoft.Network/virtualNetworks/vnet-iaclab-cicd-wus/subnets/subnet-agents",
    "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-cicd-cnc/providers/Microsoft.Network/virtualNetworks/vnet-iaclab-cicd-cnc/subnets/subnet-agents",
  ]

  admin_ip       = trimspace(var.admin_ip_address)
  admin_ip_valid = nonsensitive(can(regex("^(\\d{1,3}\\.){3}\\d{1,3}$", local.admin_ip)))
}
