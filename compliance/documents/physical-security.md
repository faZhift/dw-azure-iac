# Physical and environmental security (inherited)

> **Status: populated** from the deployed system. It changes only through pull requests, in the same PR as the change it describes.

Every component runs in Microsoft Azure datacenters in West US, Canada Central
and North Central US (plus Microsoft-managed backup copies in East US and
Canada East). Physical access control, environmental protection, power and
equipment security are Microsoft's responsibility and are covered by its ISO
27001 certificate and SOC 2 Type II report ({{link:STMT-SHARED-RESP}}).

The operator's workstation is covered by {{link:POL-AUP}}. It locks after five
minutes without input (AC-11, below). Since stage 08 (October 2026) it no
longer runs the build agent: the pipeline runs on Managed DevOps Pools in Azure.

{{control:AC-11}}

{{control:PE-3}}
