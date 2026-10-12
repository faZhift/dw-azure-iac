# The golden pipeline-agent image (stage 08e, owner 2026-10-12): Canonical's
# Ubuntu 24.04 LTS for ARM64, with security updates applied and the pinned,
# hash-checked toolchain (scripts/toolchain) baked into /opt/iaclab, scanned
# by Trivy, then generalized and published to Canada Central's gallery
# (gal_iaclab_cicd_cnc), with a replica in West US. West US's gallery gets
# its own copy through Terraform (terraform/shared/cicd-wus), made from that
# replica, and both pools are pinned to the version.
#
# Tier 0: whoever publishes the image controls every pipeline agent, so this
# runs only in the deploy pipeline's "Build agent image" stage, on the
# owner's PC agent, signed in as the owner (use_azure_cli_auth) - never on a
# pool, never as a pipeline identity, never in a pull request's dry run.
#
# Run by the pipeline (scripts/generate-pipeline.py, BuildAgentImage); all
# inputs are passed with -var. Packer and its Azure plugin are pinned and
# hash-checked in scripts/toolchain/versions.env.

packer {
  required_version = ">= 1.16.0"
  required_plugins {
    azure = {
      source  = "github.com/hashicorp/azure"
      version = "= 2.6.4" # installed from the hash-checked release, never fetched by Packer
    }
  }
}

variable "subscription_id" {
  type = string
}

variable "image_version" {
  description = "The version to publish (AGENT_IMAGE_VERSION)."
  type        = string
  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+$", var.image_version))
    error_message = "The image_version must look like 1.0.0."
  }
}

variable "base_image_version" {
  description = "The exact Canonical image version built from (resolved by the pipeline, recorded with the evidence) - never 'latest', so a build is reproducible."
  type        = string
}

variable "allowed_ip" {
  description = "The only address allowed to reach the temporary build VM over SSH: the owner's PC (Library secret ADMIN_IP_ADDRESS)."
  type        = string
  sensitive   = true
}

variable "evidence_dir" {
  description = "Local folder that receives the SBOM and the vulnerability report."
  type        = string
}

locals {
  resource_group = "rg-iaclab-cicd-cnc"
  gallery        = "gal_iaclab_cicd_cnc"
  definition     = "img-iaclab-agent-ubuntu2404-arm64"
}

source "azure-arm" "agent" {
  use_azure_cli_auth = true
  subscription_id    = var.subscription_id

  image_publisher = "canonical"
  image_offer     = "ubuntu-24_04-lts"
  image_sku       = "server-arm64"
  image_version   = var.base_image_version
  os_type         = "Linux"

  # Bpsv2 is the subscription's only ARM64 virtual-machine quota (10 vCPUs
  # per region, checked 2026-10-12); about $0.03 for a half-hour build.
  vm_size = "Standard_B2ps_v2"

  # Temporary resources (VM, disk, network card, public IP, network
  # security group, virtual network) go into the runners' resource group
  # and Packer deletes them at the end; the build VM accepts SSH only from
  # the owner's PC.
  build_resource_group_name    = local.resource_group
  allowed_inbound_ip_addresses = [var.allowed_ip]

  # Replicated to West US too: Azure copies a version into another
  # gallery only from a replica of it in that gallery's region, and West
  # US's own copy (Terraform, shared/cicd-wus) is made from this replica.
  # Without it, deploy #20261012.11 failed "Gallery image ... not found".
  shared_image_gallery_destination {
    subscription         = var.subscription_id
    resource_group       = local.resource_group
    gallery_name         = local.gallery
    image_name           = local.definition
    image_version        = var.image_version
    replication_regions  = ["canadacentral", "westus"]
    storage_account_type = "Standard_LRS"
  }

  azure_tags = {
    workload            = "iaclab"
    purpose             = "cicd-agent-image-build"
    managedBy           = "packer"
    data_classification = "internal"
  }
}

build {
  sources = ["source.azure-arm.agent"]

  provisioner "shell" {
    inline = ["mkdir -p /tmp/iaclab/toolchain /tmp/iaclab/evidence"]
  }

  # The same installer and pins the pools use (a trailing slash copies the
  # folder's contents).
  provisioner "file" {
    source      = "${path.root}/../../scripts/toolchain/"
    destination = "/tmp/iaclab/toolchain"
  }

  provisioner "file" {
    source      = "${path.root}/provision.sh"
    destination = "/tmp/iaclab/provision.sh"
  }

  provisioner "shell" {
    environment_vars = [
      "IMAGE_VERSION=${var.image_version}",
      "BASE_IMAGE_VERSION=${var.base_image_version}",
    ]
    execute_command = "chmod +x '{{ .Path }}'; sudo env {{ .Vars }} bash '{{ .Path }}'"
    inline          = ["bash /tmp/iaclab/provision.sh"]
  }

  # The SBOM and the vulnerability report, for the evidence store.
  provisioner "file" {
    direction   = "download"
    source      = "/tmp/iaclab/evidence/"
    destination = "${var.evidence_dir}/"
  }

  # Generalize (Managed DevOps Pools supports only generalized images):
  # remove the build user, SSH host keys and machine identity.
  provisioner "shell" {
    execute_command = "chmod +x '{{ .Path }}'; sudo env {{ .Vars }} bash '{{ .Path }}'"
    inline = [
      "rm -rf /tmp/iaclab",
      "/usr/sbin/waagent -force -deprovision+user && export HISTSIZE=0 && sync",
    ]
  }
}
