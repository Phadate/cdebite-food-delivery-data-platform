# Azure and Databricks infrastructure

Terraform uses two roots with separate Azure Blob state keys. Apply the Azure root first because the Databricks root reads its outputs.

| Root | Managed resources |
| --- | --- |
| [Azure](../infra/terraform) | Platform resource group, VNet and NSGs, private DNS and endpoints, ADLS Gen2, Key Vault, Linux VM, Databricks workspace and access connector, and the Entra dbt application and service principal. |
| [Databricks](../infra/databricks) | Access connector storage credential, external locations, Unity Catalog catalogs and schemas, SQL warehouse, service principal registration, entitlements and data grants. |

The Azure storage account contains private `landing`, `bronze`, `silver`, `gold`, `metastore` and `airflow-logs` containers. The Databricks catalogs point to managed storage paths in `metastore`. Verify the actual table location with `DESCRIBE DETAIL` before planning a move to a different container. The declared warehouse is 2X-Small serverless, one cluster and 15-minute auto-stop. Its configuration depends on regional availability and quota.

## Bootstrap a new environment

1. Create a shared resource group, an Azure Blob state account and a private state container. Grant the Terraform operator Azure Blob data-plane access. Keep state separate from analytical storage.
2. Create an RBAC-enabled Key Vault in that shared resource group. Plan how the Terraform runner and VM will reach it over the private endpoint. The Azure root manages the vault and separately reads it as a data source, so it expects the vault to exist before the first plan. Import the vault into the Azure state.
3. Set your backend values in [Azure backend](../infra/terraform/backend.tf), [Databricks backend](../infra/databricks/backend.tf) and the [Databricks remote-state block](../infra/databricks/providers.tf). Keep the Databricks root's state key separate from the Azure state key it reads.
4. Prepare a private `terraform.tfvars` from the [example](../infra/terraform/terraform.tfvars.example). Supply your own subscription, shared resource group, vault, runtime principal object ID and SSH source CIDR. Set `compute_ssh_public_key` to the public key contents. Review all example values before using them.

```bash
az login
az account set --subscription '<YOUR_SUBSCRIPTION_ID>'

terraform -chdir=infra/terraform init
terraform -chdir=infra/terraform import azurerm_key_vault.cdebite '<YOUR_KEY_VAULT_RESOURCE_ID>'
terraform -chdir=infra/terraform plan
```

Review the plan before running `terraform -chdir=infra/terraform apply`. Apply from a runner that can reach the vault and state backend. An existing environment with its vault already in state skips the import step.

Once Azure is ready, run the Databricks root using an identity authorized to manage the warehouse and Unity Catalog. Check the planned grants and warehouse ACL before applying.

```bash
export DATABRICKS_AUTH_TYPE=azure-cli
terraform -chdir=infra/databricks init
terraform -chdir=infra/databricks plan
```

Apply with `terraform -chdir=infra/databricks apply` after review. Use the [Azure outputs](../infra/terraform/outputs.tf) for the storage account, Key Vault URI, Databricks workspace URL and dbt application ID. Both the host and the warehouse HTTP path are required in dbt.

## Identity and network checks

- The Airflow VM identity reads Key Vault and writes to ADLS. The Databricks access connector identity backs the Unity Catalog storage credential.
- The Entra dbt principal is registered in the workspace and given Databricks SQL access, warehouse use, catalog and schema grants, and `READ_FILES` on Landing. The Terraform caller receives the interactive developer grants. Verify the exact principal and effective grants if the live workspace has drifted.
- The VM has a public IP and a restricted SSH NSG rule. The production Airflow API server binds on VM loopback. Use an SSH tunnel from the approved admin address.
- The Databricks workspace is VNet-injected and has private endpoint configuration. The workspace's public access setting remains enabled in Terraform. The ADLS firewall default is `Allow`, while anonymous container access and shared-key authentication are disabled. A production lockdown needs a verified route from the actual SQL warehouse to the ADLS endpoint before changing the default to `Deny`.
- The VM needs outbound reachability to AWS, Supabase, Google APIs, the image registry and SMTP if alerts are enabled. Azure Managed Identity covers Azure calls. AWS credentials come from the configured Airflow Key Vault variable.

The dbt client credential is written to Key Vault and also exists in Terraform state. Restrict access to both. Terraform rotation requires a later apply and a coordinated refresh of the GitHub test credential. See [deployment](deployment.md) and the [README secret table](../README.md#3-populate-azure-key-vault).
