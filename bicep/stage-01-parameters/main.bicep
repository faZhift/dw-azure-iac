// Stage 01 — the same storage account, made deployable more than once.
//
// Every hardcoded value from stage 00 is now either a parameter (caller decides)
// or a variable (the template decides, deterministically).

targetScope = 'resourceGroup'

// ---------------------------------------------------------------------------
// Parameters — inputs the caller supplies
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

@description('Azure region. Defaults to wherever the resource group already is.')
param location string = resourceGroup().location

@description('Storage redundancy. Local is fine for dev; prod should be zone or geo redundant.')
@allowed([
  'Standard_LRS'
  'Standard_ZRS'
  'Standard_GRS'
  'Standard_GZRS'
])
param storageSku string = 'Standard_LRS'

// ---------------------------------------------------------------------------
// Variables — values the template derives, never passed in
// ---------------------------------------------------------------------------

// Storage account names: 3-24 chars, lowercase alphanumeric, globally unique.
// Budget:  'st' (2) + workloadName (<=10) + environment (<=4) + suffix (6) = 22 max.
var nameSuffix = take(uniqueString(resourceGroup().id), 6)
var storageAccountName = toLower('st${workloadName}${environment}${nameSuffix}')

var commonTags = {
  workload: workloadName
  environment: environment
  managedBy: 'bicep'
  repo: 'azure-iac-lab'
}

// ---------------------------------------------------------------------------
// Resources
// ---------------------------------------------------------------------------

resource storage 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: storageAccountName
  location: location
  tags: commonTags
  sku: {
    name: storageSku
  }
  kind: 'StorageV2'
  properties: {
    accessTier: 'Hot'
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
    allowBlobPublicAccess: false
  }
}

// ---------------------------------------------------------------------------
// Outputs — values other templates or pipeline steps may need
// ---------------------------------------------------------------------------

@description('Generated name of the storage account.')
output storageAccountName string = storage.name

@description('Resource ID, for use in RBAC assignments and diagnostic settings.')
output storageAccountId string = storage.id

@description('Blob service endpoint.')
output primaryBlobEndpoint string = storage.properties.primaryEndpoints.blob
