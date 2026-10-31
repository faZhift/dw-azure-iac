# Network firewalls (stage 08f, owner 2026-10-12): the evidence account and the agent VNet's flow-log account admit only
# the two agent subnets (either region's pool may run any chain), the
# owner's PC (ADMIN_IP_ADDRESS: tier 0 and break-glass runs) and Azure's
# trusted services. "Deny" since stage 08f PR 5 (2026-10-14), after a day
# of storage and Key Vault logs showed every real caller is admitted.
# "Allow" here is the emergency switch, by PR.

# The owner's public IPv4 address. Set by the pipeline (TF_VAR_admin_ip_address,
# from the Library secret ADMIN_IP_ADDRESS in vg-iaclab-contacts); for a
# local plan, set TF_VAR_admin_ip_address yourself. Never in the repository.
variable "admin_ip_address" {
  description = "The owner's public IPv4 address (the PC agent), admitted through the firewalls."
  type        = string
  sensitive   = true
}

# External auditors' addresses, admitted through the EVIDENCE account's
# firewall only, for the length of an engagement (stage 08f PR 5). Set by
# the pipeline (TF_VAR_auditor_ip_addresses, from the Library secret
# AUDITOR_IP_ADDRESSES in vg-iaclab-contacts); none between engagements.
# Procedure: compliance/README.md, "Giving an auditor access".
variable "auditor_ip_addresses" {
  description = "External auditors' public IPv4 addresses or ranges, comma-separated, or none."
  type        = string
  sensitive   = true
  default     = "none"
}

locals {
  firewall_default_action = "Deny"

}

# The agents' VNet flow logs (stage 08f) went in the burn-down (BD-A, owner
# 2026-10-31): the pipeline runs on the owner's PC, and the agent VNets go
# with BD-B.
