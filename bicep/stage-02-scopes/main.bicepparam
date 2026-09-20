using './main.bicep'

// Development environment. Cheapest redundancy, since nothing here is precious.
param workloadName = 'iaclab'
param environment = 'dev'
param location = 'eastus'
param storageSku = 'Standard_LRS'
