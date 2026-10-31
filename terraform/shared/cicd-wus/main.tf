# Tier 0, West US: the pipeline's runners - the Managed DevOps Pool and the
# pipeline identity id-iaclab-pipeline-wus (module agent-pool). One of the
# shared roots - see terraform/shared/README.md.
#
# Why tier 0 (owner, 2026-10-11, stage 08d option A): the identity that
# deploys must not be able to change who it is or where it runs. The
# pipeline identities' role (role-iaclab-pipeline-deployer, in
# terraform/shared/identity) excludes writing managed identities, their
# federated credentials, pools and Dev Centers - a hijacked pipeline run
# could otherwise plant a backdoor sign-in for itself. So this root, like
# shared/identity, runs only on the owner's PC agent, signed in as the owner.
#
# Its own root per region (not in shared/identity): shared/identity reads no
# region, so no outage ever blocks a permissions change; this root reads
# only West US (the Dev Center project it uses is in Canada Central, but is
# passed as an ID string, never read), and its state lives in West US's home.
#
# Moved here from terraform/shared/wus in stage 08d (import blocks below):
# nothing changes in Azure. Changed only through pull requests.

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
  }
}

# No credentials block: the owner's `az login` on the PC agent (tier 0).
provider "azurerm" {
  features {}
}

# The agent image's cross-region copy (module agent-pool, stage 08e); the
# owner's `az login` too.
provider "azapi" {}

# The golden agent image version both pools run (stage 08e):
# AGENT_IMAGE_VERSION in scripts/toolchain/versions.env - the one file that
# pins the whole toolchain, so the image, the pools and the pipeline can't
# disagree.
locals {
  toolchain = { for line in split("\n", replace(file("${path.module}/../../../scripts/toolchain/versions.env"), "\r", "")) :
  split("=", line)[0] => split("=", line)[1] if can(regex("^[A-Z0-9_]+=", line)) }
}

# Who is running this root - must be the owner, never a pipeline identity.
data "azurerm_client_config" "current" {}

# The burn-down (BD-B, owner 2026-10-31; ADR-0016): West US's Managed DevOps
# Pool and everything under it - the dev center and project, the image
# gallery, the agent VNet, subnet and NSG, the pipeline identity and their
# role assignments and diagnostic settings - are destroyed by this root
# declaring them no more. Every job runs on the owner's PC agent (local-pc).
# The code as it ran is in git (main before BD-B).
