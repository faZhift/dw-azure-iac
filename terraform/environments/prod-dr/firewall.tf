# Network firewalls (stage 08f, owner 2026-10-12): this environment's Key Vault and flow-log storage account admit only
# the two agent subnets (either region's pool may run any chain), the
# owner's PC (ADMIN_IP_ADDRESS: tier 0 and break-glass runs) and Azure's
# trusted services. "Allow" until a day of logs has shown every real caller
# is covered; a later pull request turns it to "Deny".

locals {
  firewall_default_action = "Allow"

  # Strings, not data sources: planning this root never reads tier 0's
  # cicd roots or another region. [0] West US, [1] Canada Central.
  agent_subnet_ids = [
    "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-cicd-wus/providers/Microsoft.Network/virtualNetworks/vnet-iaclab-cicd-wus/subnets/subnet-agents",
    "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-cicd-cnc/providers/Microsoft.Network/virtualNetworks/vnet-iaclab-cicd-cnc/subnets/subnet-agents",
  ]
}
