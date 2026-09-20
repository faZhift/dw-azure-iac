// Stage 00 — the smallest useful Bicep template.
//
// Deliberately hardcoded. Everything wrong with that is the subject of stage 01.

targetScope = 'resourceGroup'

resource storage 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: 'stiaclab00devfazhi'
  location: 'eastus'
  sku: {
    name: 'Standard_LRS'
  }
  kind: 'StorageV2'
  properties: {
    accessTier: 'Hot'
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
    allowBlobPublicAccess: false
  }
}

output storageAccountName string = storage.name
output primaryBlobEndpoint string = storage.properties.primaryEndpoints.blob
