// Stage 02 — a subscription-scoped deployment that creates its own resource group.
//
// Stages 00 and 01 assumed a resource group already existed. Real IaC owns the
// container too, which means deploying at a higher scope than the resources.

targetScope = 'subscription'

// ---------------------------------------------------------------------------
// Parameters
// ---------------------------------------------------------------------------

@description('Short name for the workload. Becomes part of every resource name.')
@minLength(3)
@maxLength(10)
param workloadName string = 'iaclab'

@description('Deployment environment. Drives both naming and SKU selection.')
@allowed([
  'dev'
  'test'
  'prod'
])
param environment string = 'dev'

// At subscription scope there is no resourceGroup() to inherit a location from,
// so this has to be an explicit decision rather than a default.
@description('Azure region for the resource group and everything inside it.')
param location string = 'eastus'

@description('Storage redundancy. Local is fine for dev; prod should be zone or geo redundant.')
@allowed([
  'Standard_LRS'
  'Standard_ZRS'
  'Standard_GRS'
  'Standard_GZRS'
])
param storageSku string = 'Standard_LRS'

// ---------------------------------------------------------------------------
// Variables
// ---------------------------------------------------------------------------

var resourceGroupName = 'rg-${workloadName}-${environment}-${location}'

var commonTags = {
  workload: workloadName
  environment: environment
  managedBy: 'bicep'
  repo: 'azure-iac-lab'
}

// ---------------------------------------------------------------------------
// Resources
// ---------------------------------------------------------------------------

resource rg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: resourceGroupName
  location: location
  tags: commonTags
}

// A subscription-scoped template cannot declare a storage account directly.
// Crossing into the resource group requires a module with an explicit scope.
module storage 'modules/storage.bicep' = {
  name: 'deploy-storage-${environment}'
  scope: rg
  params: {
    workloadName: workloadName
    environment: environment
    location: location
    storageSku: storageSku
    tags: commonTags
  }
}

// ---------------------------------------------------------------------------
// Outputs
// ---------------------------------------------------------------------------

@description('Name of the resource group this deployment created.')
output resourceGroupName string = rg.name

@description('Generated name of the storage account, surfaced up from the module.')
output storageAccountName string = storage.outputs.storageAccountName

@description('Resource ID of the storage account.')
output storageAccountId string = storage.outputs.storageAccountId
