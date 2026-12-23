# Azure infrastructure

The Terraform configuration provisions the production Azure foundation for CDEBite.

## Resources

- Existing `CDC_Lakehouse_Lab` resource group for Terraform state and Key Vault.
- Dedicated data-platform resource group containing ADLS Gen2 and Databricks.
- Private virtual network, private DNS zones, and private endpoints.
- VNet-injected Databricks workspace with no public IP.
- Private compute VM for Terraform and Airflow network testing.
- Managed identities and least-privilege RBAC.

The platform resources are created in `germanywestcentral`, where Azure Databricks
is available for this subscription. The existing shared resources remain in
`CDC_Lakehouse_Lab`.

## Terraform resource diagram

```mermaid
flowchart LR
  Production["production Terraform"]

  subgraph SharedRG["CDC_Lakehouse_Lab"]
    SharedRGNode["Existing resource group"]
    StateAccount["sttfstatecdcdev001"]
    StateContainer["tfstate container"]
    KeyVault["cdebitekv"]
  end

  subgraph DataRG["rg-cdebite-data-platform"]
    DataRGNode["Resource group"]
    VNet["vnet-cdebite-data-platform"]
    NSG["Databricks NSG"]
    PESubnet["Private endpoint subnet"]
    computeSubnet["compute subnet"]
    PublicSubnet["Databricks public subnet"]
    PrivateSubnet["Databricks private subnet"]
    DNS["Storage, Key Vault, and Databricks DNS zones"]
    StoragePE["Storage private endpoint"]
    StorageBlobPE["Storage Blob private endpoint"]
    KeyVaultPE["Key Vault private endpoint"]
    DatabricksPE["Databricks private endpoint"]
    Storage["ADLS Gen2 account"]
    Containers["landing / bronze / silver / gold"]
    Databricks["Azure Databricks workspace"]
    AccessConnector["Databricks access connector"]
    ManagedRG["Databricks managed resource group"]
    compute["vm-cdebite-prod-compute"]
  end

  subgraph Identity["Microsoft Entra identities"]
    RuntimeSP["Runtime service principal"]
    ConnectorIdentity["Access connector managed identity"]
  end

  SharedRGNode --> StateAccount
  SharedRGNode --> KeyVault
  StateAccount --> StateContainer

  Production --> DataRGNode
  DataRGNode --> VNet
  VNet --> NSG
  VNet --> PESubnet
  VNet --> computeSubnet
  VNet --> PublicSubnet
  VNet --> PrivateSubnet
  VNet --> DNS
  PESubnet --> StoragePE --> Storage
  PESubnet --> StorageBlobPE --> Storage
  PESubnet --> KeyVaultPE --> KeyVault
  PESubnet --> DatabricksPE --> Databricks
  DNS --> StoragePE
  DNS --> StorageBlobPE
  DNS --> KeyVaultPE
  DNS --> DatabricksPE
  Storage --> Containers
  PublicSubnet --> Databricks
  PrivateSubnet --> Databricks
  Databricks --> AccessConnector
  AccessConnector --> ConnectorIdentity
  Databricks --> ManagedRG
  computeSubnet --> compute

  RuntimeSP -->|"Storage Blob Data Contributor"| Storage
  ConnectorIdentity -->|"Storage Blob Data Contributor"| Storage
  RuntimeSP -->|"Existing Key Vault Secrets User assignment"| KeyVault

  StateAccount -->|"Remote backend"| Production
```

The production configuration uses the existing `sttfstatecdcdev001` account as its
remote backend. It reuses `cdebitekv` from `CDC_Lakehouse_Lab` and creates the
`rg-cdebite-data-platform` platform resource group.

The runtime service principal already has the `Key Vault Secrets User` role on
`cdebitekv`, so Terraform does not create a duplicate role assignment.

Terraform imports and manages the existing `cdebitekv` resource. Public network
access is disabled and private endpoint access is configured through the platform
network.

## Temporary public-access test

Public storage access is disabled by default. For a short-lived browser test:

```bash
MY_IP=$(curl -sS https://ifconfig.me)

terraform -chdir=infra/terraform apply \
  -target=module.storage.azurerm_storage_account.this \
  -var enable_public_access_for_test=true \
  -var "test_client_ip=${MY_IP}/32" \
  -var "compute_ssh_public_key=$(ssh-keygen -y -f ~/.ssh/cdebitekeypair.pem)"
```

The storage account remains private-by-default because:

- `network_rules.default_action` is `Deny`.
- Only the test IP is allowed.
- `enable_public_access_for_test` defaults to `false`.

Immediately relock the account after verification:

```bash
terraform -chdir=infra/terraform apply \
  -target=module.storage.azurerm_storage_account.this \
  -var enable_public_access_for_test=false \
  -var test_client_ip= \
  -var "compute_ssh_public_key=$(ssh-keygen -y -f ~/.ssh/cdebitekeypair.pem)"
```

Verify the final state:

```bash
az storage account show \
  --name stcdebite41bzpq \
  --resource-group rg-cdebite-data-platform \
  --query "{publicNetworkAccess:publicNetworkAccess,defaultAction:networkRuleSet.defaultAction,ipRules:networkRuleSet.ipRules}" \
  -o json
```

## Apply production infrastructure

```bash
terraform -chdir=infra/terraform init
terraform -chdir=infra/terraform apply \
  -var subscription_id=<subscription-id> \
  -var runtime_principal_object_id=<runtime-service-principal-object-id> \
  -var "compute_ssh_public_key=$(ssh-keygen -y -f ~/.ssh/cdebitekeypair.pem)"
```

The production backend uses the existing `sttfstatecdcdev001` storage account in
`CDC_Lakehouse_Lab`. The existing `cdebitekv` Key Vault is reused rather than
provisioned again.

## Secret handling

Upload the Google service-account JSON to the existing Key Vault separately:

```bash
az keyvault secret set \
  --vault-name <key-vault-name> \
  --name google-service-account-json \
  --file elevated-epoch-382310-6247e8277a49.json \
  --encoding utf-8
```

Never store the service-account JSON or its private key in Terraform variables or source control.
