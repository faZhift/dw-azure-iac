// Storage account module. Runs at resource-group scope — the scope is decided by
// the caller's `scope:` property, not by anything in this file.

targetScope = 'resourceGroup'

@description('Short name for the workload. Becomes part of the account name.')
@minLength(3)
@maxLength(10)
param workloadName string

@description('Deployment environment.')
@allowed([
  'dev'
  'test'
  'prod'
])
param environment string

@description('Azure region.')
param location string

@description('Storage redundancy SKU.')
param storageSku string

@description('Tags applied by the caller, so tagging policy lives in one place.')
param tags object = {}

// Names: 3-24 chars, lowercase alphanumeric, globally unique.
// 'st' (2) + workloadName (<=10) + environment (<=4) + suffix (6) = 22 max.
var nameSuffix = take(uniqueString(resourceGroup().id), 6)
var storageAccountName = toLower('st${workloadName}${environment}${nameSuffix}')

resource storage 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: storageAccountName
  location: location
  tags: tags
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

@description('Generated name of the storage account.')
output storageAccountName string = storage.name

@description('Resource ID, for use in RBAC assignments and diagnostic settings.')
output storageAccountId string = storage.id

@description('Blob service endpoint.')
output primaryBlobEndpoint string = storage.properties.primaryEndpoints.blob
