# Every Terraform resource type used in terraform/, and the controls
# (compliance/controls) it helps implement. The completeness check fails
# a pull request that introduces a resource type missing from this list -
# so nothing new is deployed without someone deciding what it means for
# compliance (and whether it needs its own diagnostic setting).
@{
    ResourceTypes = @(
        @{ Type = 'azurerm_resource_group';                       Controls = @('CM-8', 'CM-12');          Note = 'Tagged containers per environment and region' }
        @{ Type = 'azurerm_virtual_network';                      Controls = @('SC-7');                   Note = 'DMZ and internal networks, non-overlapping ranges' }
        @{ Type = 'azurerm_subnet';                               Controls = @('SC-7', 'CM-7');           Note = 'App and data tiers separated' }
        @{ Type = 'azurerm_network_security_group';               Controls = @('SC-7', 'CM-7');           Note = 'Deny-by-default rules' }
        @{ Type = 'azurerm_subnet_network_security_group_association'; Controls = @('SC-7');            Note = 'Every subnet has an NSG' }
        @{ Type = 'azurerm_service_plan';                         Controls = @('CM-8');                   Note = 'The review app''s App Service plan (stage 07): F1 in prod since wind-down W-5 (test until W-4), B1 in prod-dr and in prod; metrics only, no log categories' }
        @{ Type = 'azurerm_linux_web_app';                        Controls = @('AC-3', 'SC-7', 'SC-8', 'AU-12'); Note = 'The review app (stage 07): ethical wall, access restricted to the owner and the agent subnet, HTTPS/TLS 1.2 only, no basic-auth publishing; all six log categories to Log Analytics' }
        @{ Type = 'azurerm_private_endpoint';                     Controls = @('SC-7', 'SC-8');           Note = 'Prod SQL on a private address in subnet-data (stage 07), behind nsg-data; no log categories' }
        @{ Type = 'azurerm_private_dns_zone';                     Controls = @('SC-7', 'SC-8');           Note = 'privatelink.database.windows.net: the server name answers privately inside the internal VNet only, keeping the app on the private path; no log categories' }
        @{ Type = 'azurerm_private_dns_zone_virtual_network_link'; Controls = @('SC-7');                 Note = 'The private zone linked to the internal VNet only (agents and the owner keep public resolution); no log categories' }
        @{ Type = 'azurerm_virtual_network_peering';              Controls = @('SC-7');                   Note = 'DMZ-internal connectivity, filtered by NSGs' }
        @{ Type = 'azurerm_network_watcher';                      Controls = @('SI-4');                   Note = 'Required for flow logs' }
        @{ Type = 'azurerm_network_watcher_flow_log';             Controls = @('SI-4', 'AU-2', 'AU-12');  Note = 'Network traffic records + traffic analytics' }
        @{ Type = 'azurerm_log_analytics_workspace';              Controls = @('AU-2', 'AU-9', 'AU-11');  Note = 'Central log store, retention and caps' }
        @{ Type = 'azurerm_monitor_diagnostic_setting';           Controls = @('AU-2', 'AU-12');          Note = 'Per-resource audit logging (owner rule: every resource its own setting)' }
        @{ Type = 'azurerm_storage_account';                      Controls = @('SC-8', 'SC-28', 'CP-6', 'CP-9'); Note = 'State storage and replicas; flow-log storage; evidence and write-once archives' }
        @{ Type = 'azurerm_storage_container';                    Controls = @('CP-9', 'AC-3');           Note = 'Private containers' }
        @{ Type = 'azurerm_key_vault_key';                        Controls = @('SC-12', 'SC-13');         Note = 'Matter keys (stage 07): one per matter and per matter account, RSA 3072, rotated yearly, expiring after two (STD-CRYPTO section 4); key operations logged by the vault (AuditEvent)' }
        @{ Type = 'azurerm_storage_encryption_scope';             Controls = @('SC-28', 'SC-12');         Note = 'One per matter (stage 07): the container''s only scope, with the matter''s own key and infrastructure encryption; disabled at disposition (crypto-shredding); no log categories' }
        @{ Type = 'azurerm_management_lock';                      Controls = @('CM-5');                   Note = 'CanNotDelete locks on state and production storage; no log categories (lock changes appear in the Activity Log)' }
        @{ Type = 'azurerm_role_assignment';                      Controls = @('AC-2', 'AC-3', 'AC-6');   Note = 'All access granted as code' }
        @{ Type = 'azurerm_key_vault';                            Controls = @('SC-12', 'AC-3');          Note = 'Secrets store, RBAC authorization' }
        @{ Type = 'azurerm_key_vault_secret';                     Controls = @('SC-12', 'IA-5');          Note = 'Password-free connection string' }
        @{ Type = 'azurerm_mssql_server';                         Controls = @('IA-2', 'SC-8', 'AC-3');   Note = 'Entra-only authentication, TLS 1.2' }
        @{ Type = 'azurerm_mssql_database';                       Controls = @('CP-9', 'SC-28', 'CP-10'); Note = 'Backups, TDE, geo-restore / copy for DR' }
        @{ Type = 'azapi_resource';                               Controls = @('CP-9', 'SC-28', 'AU-6');  Note = 'Free-offer databases (dev, test); the security-changes activity-log alert (AU-6)' }
        @{ Type = 'azurerm_mssql_firewall_rule';                  Controls = @('SC-7');                   Note = 'The owner''s IP from a Library secret only while set (none = no rule, stage 08c)' }
        @{ Type = 'azurerm_mssql_virtual_network_rule';           Controls = @('SC-7');                   Note = 'App subnet only' }
        @{ Type = 'azurerm_mssql_server_extended_auditing_policy'; Controls = @('AU-2', 'AU-12');         Note = 'Server-wide audit of logins and queries' }
        @{ Type = 'azurerm_mssql_server_microsoft_support_auditing_policy'; Controls = @('AU-2', 'SA-9'); Note = 'Audits Microsoft support engineers'' actions' }
        @{ Type = 'azurerm_mssql_server_dns_alias';               Controls = @('CP-7', 'CP-10');          Note = 'Drill alias' }
        @{ Type = 'azapi_resource_action';                        Controls = @('CP-7', 'CP-10', 'CM-2', 'SI-12');  Note = 'Legal holds placed and released by PR (stage 07, SI-12); prod DNS alias create / failover / failback; retiring old agent image versions (stage 08e retention)' }
        @{ Type = 'azapi_update_resource';                        Controls = @('CP-9', 'AU-9');           Note = 'Settings azurerm 4.81 cannot send: write-once (time-based immutable) long-term database backups; attaching each workspace''s transformation rule (the rule itself is mapped below). No log categories (changes appear in the Activity Log)' }
        @{ Type = 'azurerm_monitor_data_collection_rule';         Controls = @('AU-9', 'IA-5');          Note = 'Workspace transformation: request logs keep cookie names, never their values (session IDs are secrets; R-36, PR 07-8d1). Its own diagnostic setting sends LogErrors' }
        @{ Type = 'azurerm_storage_management_policy';            Controls = @('AU-11', 'SI-12');         Note = 'Archive lifecycle: delete the day after the 365-day write-once period (STD-RETENTION); no log categories' }
        @{ Type = 'azurerm_consumption_budget_subscription';      Controls = @('CA-7');                   Note = 'Cost anomaly detection (availability / capacity)' }
        @{ Type = 'azurerm_policy_definition';                    Controls = @('RA-2', 'CM-6');           Note = 'Custom audit-only policy: data_classification tag; no log categories' }
        @{ Type = 'azurerm_subscription_policy_assignment';       Controls = @('CA-7', 'CM-6');           Note = 'Report-only compliance initiatives (10 frameworks), the data_classification audit and the deny guardrails (enforced); no log categories - decisions reach the Activity Log' }
        @{ Type = 'azurerm_policy_set_definition';                Controls = @('CM-6', 'CM-7', 'SC-8');   Note = 'Deny guardrails initiative (G1-G10): storage, SQL, Key Vault, Log Analytics and App Service settings that may never be weakened, and resources kept in their resource group''s region; no log categories' }
        @{ Type = 'azurerm_subscription_policy_exemption';        Controls = @('CA-7', 'PM-9');           Note = 'Accepted policy findings (Waiver/Mitigated) with reasons, expiring yearly; no log categories - changes reach the Activity Log' }
        @{ Type = 'azurerm_resource_group_policy_exemption';      Controls = @('CA-7', 'PM-9');           Note = 'Accepted policy findings scoped to dev/test resource groups only; no log categories' }
        @{ Type = 'azurerm_resource_policy_exemption';            Controls = @('CA-7', 'PM-9');           Note = 'An accepted policy finding on one resource only (Mitigated): the private endpoint NIC has no log categories' }
        @{ Type = 'azurerm_monitor_action_group';                 Controls = @('AU-5', 'AU-6', 'IR-6');   Note = 'Emails the owner when an alert fires; no log categories (changes reach the Activity Log)' }
        @{ Type = 'azurerm_monitor_scheduled_query_rules_alert_v2'; Controls = @('AU-5');                 Note = 'Daily-cap alert across all four workspaces (five until wind-down W-4); no log categories' }
        @{ Type = 'azurerm_monitor_metric_alert';                     Controls = @('SC-5', 'SI-4');           Note = 'The public site''s request-spike alert since burn-down BD-A (a metric alert on the app''s Requests, no workspace); no log categories' }
        @{ Type = 'azurerm_security_center_contact';              Controls = @('IR-6', 'SI-4');           Note = 'Defender for Cloud emails the owner on high-severity alerts; no log categories' }
        @{ Type = 'azuread_group';                                Controls = @('AC-2', 'AC-6');           Note = 'grp-iaclab-sql-admins: SQL admin rights by group membership, defined in tier 0; no log categories (Entra audit log)' }
        @{ Type = 'azurerm_role_definition';                      Controls = @('AC-6', 'AC-5');           Note = 'Custom roles (tier 0): management locks and the deployer role for the pipeline identities, tier-0 state for the owner, read-and-create-only roles for the state archives, the matter documents and the review apps (the apps also read container properties: legal holds), subnet join for the Managed DevOps Pools service; no log categories (changes reach the Activity Log)' }
        @{ Type = 'azurerm_pim_eligible_role_assignment';         Controls = @('AC-2', 'AC-6');           Note = 'The owner''s data roles as just-in-time (PIM-eligible) assignments, stage 08g; no log categories (each activation is a role assignment write in the Activity Log, and alerts)' }
        @{ Type = 'azurerm_role_management_policy';               Controls = @('AC-2', 'AC-6', 'IA-2');   Note = 'PIM activation rules: at most 4 hours, a reason, multi-factor authentication (stage 08g); no log categories (policy changes reach the Activity Log)' }
        @{ Type = 'azurerm_managed_devops_pool';                  Controls = @('CM-2', 'SA-10', 'CP-7');  Note = 'Pipeline agents as short-lived VMs from a fixed image, one pool per region; ProvisioningLogs to the platform workspace' }
        @{ Type = 'azurerm_shared_image_gallery';                 Controls = @('CM-2', 'SR-3');           Note = 'Golden agent images, one gallery per region, published only by the tier-0 image stage (stage 08e); no log categories (changes reach the Activity Log)' }
        @{ Type = 'azurerm_shared_image';                         Controls = @('CM-2', 'CM-6', 'SR-3');   Note = 'The agent image definition: ARM64 Ubuntu 24.04 with the pinned, hash-checked toolchain - the baseline configuration of every pipeline agent (stage 08e); no log categories' }
        @{ Type = 'azurerm_dev_center';                           Controls = @('CM-8');                   Note = 'Container required by Managed DevOps Pools; all five log categories to the platform workspace' }
        @{ Type = 'azurerm_dev_center_project';                   Controls = @('CM-8');                   Note = 'Container required by Managed DevOps Pools; no log categories' }
        @{ Type = 'azurerm_user_assigned_identity';               Controls = @('IA-2', 'AC-6');           Note = 'Workload identities (pipeline per region; stage 07 review app and matter storage, tier 0): no secrets, permissions as code; no log categories' }
        @{ Type = 'azurerm_resource_provider_registration';       Controls = @('CM-7', 'CM-8');           Note = 'Only the Azure services the subscription needs are registered, as code (Managed DevOps Pools); no log categories (registrations appear in the Activity Log)' }
        @{ Type = 'azurerm_resource_provider_feature_registration'; Controls = @('CM-7', 'CM-8');         Note = 'Only the Azure features the subscription needs are switched on, as code (cross-region storage service endpoints for the agent subnets, stage 08f); no log categories (registrations appear in the Activity Log)' }
        @{ Type = 'random_string';                                Controls = @('CM-8');                   Note = 'Unique storage account name suffix' }
        @{ Type = 'terraform_data';                               Controls = @('SC-12', 'CM-2');          Note = 'Key Vault replacement trigger (PR 3c): a soft-delete retention change replaces the dev and test vaults, which Azure cannot update in place; null where purge protection is on. Exists only in Terraform state: no Azure resource, no log categories' }
    )
}
