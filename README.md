# CDEBite food delivery data platform

CDEBite brings orders, payments, delivery activity and commercial trackers into one place. Analysts can trace a reported number back to the source extract and compare order value, payment outcomes, delivery performance, promotions and app activity across consistent reporting models.

Airflow schedules daily extracts on an Azure Linux VM. Python writes Parquet to ADLS Gen2, and dbt runs the transformations on an Azure Databricks SQL warehouse. Unity Catalog governs the managed Delta tables. Production Airflow uses CeleryExecutor, Redis, PostgreSQL metadata, Azure Blob task logs and SMTP run notifications. Terraform provisions the Azure and Databricks resources. GitHub Actions runs checks, publishes Airflow images to Docker Hub and deploys an approved image digest to the VM.

![Platform Architecture](<img width="840" height="535" alt="image" src="https://github.com/user-attachments/assets/4be44c5f-5f0e-41a2-a392-2ce85f1aa4a9" />)


## Architecture

```mermaid
flowchart LR
    PG["Supabase PostgreSQL"] --> E["Airflow Python extract tasks"]
    S3["AWS S3 Parquet"] --> E
    GS["Google Sheets API"] --> E
    SSM["AWS Systems Manager"] -. database login .-> E
    KV["Azure Key Vault"] -. runtime credentials .-> E
    E --> L["ADLS landing Parquet and manifests"]
    E -. task attempt logs .-> LOG["ADLS airflow-logs"]
    L --> B["dbt staging / Bronze Delta"]
    B --> S["dbt intermediate / Silver Delta"]
    S --> G["dbt marts / Gold"]
    G --> BI["Databricks SQL analytics"]
    B -. tests and run results .-> ED["Unity Catalog elementary schema"]
    S -. tests and run results .-> ED
    G -. tests and run results .-> ED
```

| Layer | Implementation |
| --- | --- |
| Ingestion | [Python extractors](src/ingestion) cover six PostgreSQL tables, two S3 Parquet datasets and four Google Sheets. PostgreSQL credentials come from an AWS SSM SecureString. The Google service account has read access to the four sheets. |
| Storage | [LandingWriter](src/ingestion/adls_loader.py) writes Parquet directly to ADLS, verifies or versions existing files and writes a per-source manifest after the source task finishes. PostgreSQL checkpoints live in ADLS. |
| Transformations | [dbt](dbt/dbt_project.yml) reads Landing with `read_files()` and tracks loaded file paths in Bronze. Silver types, deduplicates and standardizes source records. Gold contains facts, dimensions, aggregates, views and an order KPI metric view. |
| Scheduling | [The Airflow DAG](airflow/dags/cdebite_ingestion_dag.py) runs at 09:00 Europe/Lisbon. All three source tasks must succeed before the production dbt build starts. The DAG allows one active run, disables catchup and gives tasks two retries with exponential backoff and a two-hour execution timeout per attempt. |
| Infrastructure | [Azure Terraform](infra/terraform) manages the VM, network, storage, Key Vault and workspace. [Databricks Terraform](infra/databricks) manages the SQL warehouse, storage credential, external locations, catalogs, schemas and grants. |
| Delivery | [GitHub Actions](.github/workflows) checks pull requests, builds `cdebite_test`, publishes images by Git SHA and deploys by digest after production environment approval. |

The PostgreSQL extractor uses update watermarks for users, restaurants, orders and payments. Couriers and order items use snapshots. S3 object metadata helps the extractor skip unchanged Parquet objects. Sheets are read as snapshots. Bronze, Silver and Gold are Unity Catalog schemas. Their managed tables use separate per-catalog paths in the ADLS `metastore` container. The Bronze, Silver and Gold external locations also exist, but the schema resources do not set separate managed storage roots.

The [business decision log](docs/decision.md) records the definitions for GMV, delivered order value, commission, refunds, promotions and delivery timing. It is a local promotion record. Use the current dbt profiles and Terraform for catalog names and deployment settings.

![Airflow DAG graph](<img width="1770" height="772" alt="image" src="https://github.com/user-attachments/assets/952ad911-f92d-454d-9469-e042154c57cd" />)

![dbt model lineage](<img width="1655" height="935" alt="image" src="https://github.com/user-attachments/assets/fe533b7a-b9ae-4b6f-a7dc-03efc13d22d5" />)

![Elementary test report](<img width="1764" height="951" alt="image" src="https://github.com/user-attachments/assets/9a40d7f0-3124-4a3d-9bef-b7ae5cfbc40b" />)

![Azure resource group](<img width="1950" height="1211" alt="image" src="https://github.com/user-attachments/assets/aa93e130-2def-481a-86cf-12821e449a19" />)

![Databricks Dbt tables](<img width="1858" height="1260" alt="image" src="https://github.com/user-attachments/assets/75ae9555-4429-478d-bb23-05437a8694b9" />)

## Repository structure

```text
.
├── .github/workflows/           Pull request checks, dbt integration, publish, CD
├── airflow/
│   ├── config/                  Airflow defaults bundled with the image
│   ├── dags/                    Daily source ingestion and production dbt build
│   ├── scripts/                 Production startup wrapper
│   └── docker-compose*.yaml     Local stack and production overrides
├── dbt/
│   ├── models/staging/          Bronze ingestion
│   ├── models/intermediate/     Silver clean and standardized models
│   ├── models/marts/            Gold models and order KPI metric view
│   ├── macros/                  Landing reads, schema naming and model helpers
│   ├── tests/                   Custom business and reconciliation assertions
│   └── profiles.yml             dev, test and prod for dbt and Elementary
├── docker/                      Airflow Dockerfile and build exclusions
├── infra/
│   ├── terraform/               Azure root and reusable infrastructure modules
│   └── databricks/              Workspace and Unity Catalog Terraform root
├── src/ingestion/               Extractors, ADLS writer and dbt subprocess runner
├── tests/                       Python unit tests
└── docs/                        Project guides and local assessment material
```

## Replicate the project

### Prerequisites

- Git, `uv`, Python, Azure CLI, Terraform, Docker Engine and Compose v2. Use Python **3.13** for local dbt and Elementary. The repository's default interpreter is 3.14 and the pinned Elementary CLI uses Pydantic v1.
- An Azure subscription and Entra tenant with permission to provision resources, assign roles and register applications. Use a Databricks region with the required SQL warehouse capacity, a Unity Catalog-enabled workspace and an identity that can manage its objects.
- A Supabase PostgreSQL connection with read access, an AWS identity with scoped S3 list/read access and permission to read and decrypt the chosen SSM parameter, and a Google Cloud service account with the Sheets API enabled. Copy the four spreadsheets into an account you control and share them read-only with the service account.
- A GitHub repository with Actions enabled, a Docker Hub image repository and an SMTP account if run emails are enabled.

### 1. Clone and configure development

```bash
git clone 'https://github.com/<GITHUB_OWNER>/<GITHUB_REPO>.git'
cd '<GITHUB_REPO>'
cp .env.EXAMPLE .env
uv sync --python 3.13 --locked --all-groups
```

Fill the local [environment template](.env.EXAMPLE) with your Azure endpoints, source paths and other local settings. The root template has an uppercase `.EXAMPLE` suffix. There is also a [dbt-specific template](dbt/.env.example). Set `DATABRICKS_HOST` to the workspace hostname and copy the full `DATABRICKS_HTTP_PATH` from the SQL warehouse's connection details. Set `AZURE_STORAGE_ACCOUNT_NAME` and `AZURE_STORAGE_CONTAINER_LANDING` to the landing store your developer identity can read.

The `dev` profile uses interactive user OAuth and writes to `cdebite_dev`. The `test` and `prod` profiles use service principal OAuth and write to their respective catalogs. Keep `.env`, private keys, service account JSON, state and state-backed plans out of Git.

### 2. Provision Azure and Databricks

1. Bootstrap a shared resource group, an Azure Blob state account with a private container, and an RBAC-enabled Key Vault. Give the Terraform operator data-plane access to the state and the ability to manage the generated Key Vault values. Plan for private DNS and a network route to the vault when public vault access is disabled.
2. In a private working copy, replace the existing deployment's backend settings in [Azure backend](infra/terraform/backend.tf), [Databricks backend](infra/databricks/backend.tf) and the Azure remote-state block in [Databricks providers](infra/databricks/providers.tf). Keep separate state keys and make the remote-state block point to the Azure root's key. Start with a private copy of [the variable template](infra/terraform/terraform.tfvars.example). Replace all deployment-specific inputs, including `subscription_id`, `shared_resource_group_name`, `key_vault_name`, `runtime_principal_object_id`, `compute_ssh_source_cidr` and `compute_ssh_public_key`. Supply the public key contents and restrict SSH to your admin source CIDR.
3. Log in, choose your subscription, initialize the Azure root and import the bootstrap vault before the first apply. The Azure root both manages the vault and looks it up for the dbt credential secrets.

```bash
az login
az account set --subscription '<YOUR_SUBSCRIPTION_ID>'
terraform -chdir=infra/terraform init
terraform -chdir=infra/terraform import azurerm_key_vault.cdebite '<YOUR_KEY_VAULT_RESOURCE_ID>'
terraform -chdir=infra/terraform plan
```

Review the plan before running `terraform -chdir=infra/terraform apply`. The Azure root creates the storage account and the `landing`, `bronze`, `silver`, `gold`, `metastore` and `airflow-logs` containers. It also creates the VM managed identity, the Databricks access connector and the Entra dbt identity. Read `storage_account_name`, `databricks_workspace_url`, `key_vault_uri` and `dbt_service_principal_application_id` from the Azure Terraform outputs.

4. With workspace and metastore admin access, initialize and plan the Databricks root. Review the warehouse ACL and catalog grants, then apply.

```bash
export DATABRICKS_AUTH_TYPE=azure-cli
terraform -chdir=infra/databricks init
terraform -chdir=infra/databricks plan
```

Run `terraform -chdir=infra/databricks apply` after reviewing the plan. This root provisions `cdebite_dev`, `cdebite_test` and `cdebite_prod`, each with `bronze`, `silver`, `gold` and `elementary`. It registers the service principal, sets Databricks SQL access, grants warehouse use and gives dbt `READ FILES` on Landing. Interactive dev grants are assigned to the Terraform caller. Other local users need access to the dev catalog, the warehouse and the landing external location. Verify the serverless warehouse can reach ADLS before tightening the storage firewall.

### 3. Populate Azure Key Vault

Set the following names in the vault reachable from the VM. The [production overlay](airflow/docker-compose.production.yaml), [startup wrapper](airflow/scripts/start-production.sh), [Terraform identity](infra/terraform/identity.tf) and [DAG](airflow/dags/cdebite_ingestion_dag.py) define which process reads each value.

| Secret name | Expected value |
| --- | --- |
| `airflow-config-fernet-key` | A URL-safe base64-encoded 32-byte Fernet key shared across Airflow services. Keep it stable across redeployments. |
| `airflow-config-sql-alchemy-conn` | `postgresql+psycopg://airflow:<URL_SAFE_POSTGRES_PASSWORD>@postgres/airflow`. |
| `airflow-postgres-password` | The same password as in the SQLAlchemy URI. The startup wrapper writes it to a protected runtime file under `/run`. |
| `airflow-config-jwt-secret` | A generated random signing secret shared by the Airflow components that use the execution API. |
| `airflow-config-api-secret-key` | A separate generated random API secret key. |
| `airflow-variables-admin-password` | Initial Airflow admin password used by the init service when the admin account is absent. |
| `airflow-variables-aws-credentials` | JSON object with `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` and optional `AWS_SESSION_TOKEN`. |
| `airflow-variables-databricks-client-id` | Entra application client ID written by Azure Terraform. |
| `airflow-variables-databricks-client-secret` | Matching Entra application secret written by Azure Terraform. Treat the Terraform state as sensitive. |
| `airflow-connections-airflow-logs` | Airflow connection JSON such as `{"conn_type":"wasb","login":"<YOUR_STORAGE_ACCOUNT>"}`. Omit storage keys so the provider can use the VM identity. |
| `airflow-connections-smtp-default` | Airflow SMTP connection JSON with host, port, login, password or OAuth settings, and TLS options. See the Gmail example below. |
| `airflow-variables-alert-email-to` | Recipient address for DAG success and terminal failure emails. |
| `airflow-variables-alert-email-from` | Sender address authorized by the SMTP provider. |
| `google-service-account-json` | Google service account key JSON for the four shared spreadsheets. The extractor reads this directly. |
| `dockerhub-pull-token` | Read-capable Docker Hub token consumed by the production startup wrapper. |

For the Google key, upload from a protected file with `az keyvault secret set --vault-name '<YOUR_KEY_VAULT_NAME>' --name google-service-account-json --file '<PRIVATE_KEY_FILE>' --output none`. Store the Supabase database login separately in the SSM SecureString referenced by `AWS_SSM_PG_CREDENTIALS_PARAM`. The extractor expects `host`, `dbname`, `user` and `password`, with optional connection fields such as `port`.

Example Gmail value for `airflow-connections-smtp-default` when App Passwords are permitted by the account policy. Use 2-Step Verification and a dedicated App Password. Port 587 uses STARTTLS. [Google App Passwords](https://support.google.com/accounts/answer/185833) · [Airflow SMTP connection](https://airflow.apache.org/docs/apache-airflow-providers-smtp/stable/connections/smtp.html)

```json
{
  "conn_type": "smtp",
  "host": "smtp.gmail.com",
  "port": 587,
  "login": "<YOUR_SMTP_LOGIN>",
  "password": "<YOUR_APP_PASSWORD>",
  "extra": {
    "from_email": "<YOUR_AUTHORIZED_SENDER>",
    "disable_ssl": true,
    "disable_tls": false
  }
}
```

### 4. Run Airflow

For a local UI and DAG import check, fill in the local admin password and Fernet key in `.env`, then build and start Compose. The local stack uses LocalExecutor and mounts the DAG and configuration folders. The end-to-end DAG still needs working cloud inputs. Supply the `aws_credentials` Airflow Variable and an Azure identity available inside the containers for ADLS and Key Vault. Use sandbox resources for local ingestion. A browser OAuth dbt run is easier to operate from your terminal than from an unattended worker.

```bash
docker compose --env-file .env -f airflow/docker-compose.yaml up -d --build
docker compose --env-file .env -f airflow/docker-compose.yaml ps
```

For production, install Docker Engine and Compose v2 on the VM. Put the matching Compose files and startup wrapper on the host. Configure the root VM `.env` with `AZURE_KEY_VAULT_URL` and `AIRFLOW_IMAGE=<DOCKERHUB_USER>/cdebite-airflow@sha256:<IMAGE_DIGEST>`. Copy [.env.production.example](.env.production.example) to `.env.production` and fill in its nonsecret source, storage, warehouse and runtime settings. Set `GOOGLE_SPREADSHEET_IDS` in extractor order: courier shifts, support refunds, restaurant commission contracts, marketing campaigns. Each spreadsheet uses `Sheet1`. Keep both files protected.

The [startup wrapper](airflow/scripts/start-production.sh) uses VM managed identity to fetch the Postgres password, Fernet key and Docker Hub pull token. Match its Docker Hub login username to your account when replicating. After a VM reboot, use the wrapper to restore the runtime password file before starting Compose.

```bash
sudo ./airflow/scripts/start-production.sh config --quiet
sudo ./airflow/scripts/start-production.sh pull
sudo ./airflow/scripts/start-production.sh up -d --no-build
sudo ./airflow/scripts/start-production.sh ps
sudo ./airflow/scripts/start-production.sh exec airflow-scheduler airflow dags list-import-errors
```

Production publishes the API server on `127.0.0.1:8081`. Forward that port over SSH with `ssh -N -L 8081:127.0.0.1:8081 <VM_USER>@<VM_HOST>`, then open `http://localhost:8081`. Check that PostgreSQL, Redis and the long-running Airflow services are healthy and the init service exited zero. The checked-in verification entry points are the commands above and the CD health gate. Once sources are ready, run `cdebite_ingestion` once in the UI, verify the three source tasks and `run_dbt_build`, then unpause the DAG for scheduled runs.

### 5. Run dbt and Elementary

Run these from the repository root with a configured `.env`. The `dev` debug/build commands use your Databricks user login. The target catalog is `cdebite_dev`. Landing needs to contain source data before the build.

```bash
uv run --python 3.13 --env-file .env dbt deps --project-dir dbt --profiles-dir dbt --target dev
uv run --python 3.13 --env-file .env dbt debug --project-dir dbt --profiles-dir dbt --target dev
uv run --python 3.13 --env-file .env dbt build --project-dir dbt --profiles-dir dbt --target dev
uv run --python 3.13 --env-file .env edr report --project-dir dbt --profiles-dir dbt \
  --profile-target dev --project-profile-target dev --disable-samples true
```

Use `--select +fct_orders` for a focused build. Run the full build before generating a report that needs Elementary's models and run history. The Elementary CLI runs outside the production image. Production runs dbt and writes observability tables, while the test workflow generates and uploads the HTML report.

### 6. Configure GitHub Actions and deploy

| Workflow | Trigger and result |
| --- | --- |
| [Pull request checks](.github/workflows/ci.yml) | Pull requests run Ruff, Mypy, pytest, SQLFluff, dbt parse and Azure Terraform formatting and validation. |
| [dbt integration checks](.github/workflows/dbt-ci.yml) | Matching changes on `main` or manual dispatch. Uses Python 3.13 and GitHub's `test` environment, builds `cdebite_test` and uploads the Elementary report. |
| [Publish Airflow image](.github/workflows/docker-publish.yml) | Matching changes on `main` or manual dispatch on `main`. Builds the Linux AMD64 image and publishes the full commit SHA tag and digest to Docker Hub. |
| [CD](.github/workflows/cd.yml) | Manual dispatch on `main` with the published commit SHA. Azure OIDC supplies deployment access. Azure VM Run Command updates the digest, pulls the image and recreates the stack. The job checks the guest's requested digest and container health before returning success. |

1. Create GitHub environments `test` and `production`. In `test`, add variables `DATABRICKS_HOST`, `DATABRICKS_HTTP_PATH` and `AZURE_STORAGE_ACCOUNT_NAME`, and secrets `DATABRICKS_CLIENT_ID` and `DATABRICKS_CLIENT_SECRET`.
2. Configure publish secrets `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN` with push access. For CD, use production-scoped Docker Hub credentials with pull access. Keep the VM pull token in Key Vault.
3. Require reviewers for the `production` environment and restrict deployments to `main`. Create a separate Azure deployment identity, federate it with the exact GitHub production job subject and grant VM start and Run Command access scoped to the deployment VM. Set `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, and `AZURE_SUBSCRIPTION_ID` in the production environment. Match the issuer, audience and subject from Azure Login to the Entra federated credential. [GitHub OIDC claims](https://docs.github.com/en/actions/reference/security/oidc)
4. Set `AZURE_RESOURCE_GROUP`, `AZURE_VM_NAME` and `DOCKERHUB_REPOSITORY` in the production environment. The repository's CD script uses a fixed VM checkout path. Adjust it for your VM and ensure the production Compose file and wrapper there match the release before dispatch. An image rollout does not copy host deployment files.
5. Dispatch CD with the published SHA and approve it. Check the recorded image digest and healthy services, then verify one ingestion run. Record the previously deployed digest before promotion so it can be pulled and redeployed if needed.

## Engineering notes

| Problem | What changed |
| --- | --- |
| Duplicate PySpark and dbt transforms | The exploratory Databricks PySpark implementation was retired. Git history preserves it for reference. dbt owns the Azure Bronze, Silver and Gold transformations, and Airflow controls when they run. |
| `SQLSTATE: 42501` reading Landing | The dbt service principal needs Unity Catalog `READ FILES` on the external location covering its exact ADLS path. The access connector's Azure RBAC and the schema's table grants are separate. The Terraform grant covers `cdebite-landing`; check the compiled `abfss://` URL and workspace if a staging query still fails. |
| Local landing files on Celery workers | A local staging directory couples tasks to one worker disk and can disappear after cleanup or a reboot. The DAG passes a `LandingWriter` to each extractor and uses ADLS for the handoff. The standalone extractors retain a local-output path for development. |
| Credential and Fernet drift | Local dbt uses interactive OAuth. Test and production use service principal OAuth. The VM reads runtime secrets through its managed identity. A shared Key Vault Fernet key keeps saved Airflow connection data readable across container restarts. |
| Fernet generation on system Python | A system interpreter without `cryptography` cannot import the Fernet helper. Use the project/container environment or generate a compatible key with `python3 -c 'import base64, secrets; print(base64.urlsafe_b64encode(secrets.token_bytes(32)).decode())'` in a private terminal and store it in Key Vault. |
| Gmail SMTP 535 | Use an account-authorized App Password with 2-Step Verification when basic Gmail SMTP is permitted. Use port 587 with `disable_ssl: true` and `disable_tls: false`, and keep the credential out of the environment files. |
| Missing task logs or repeated emails | Airflow writes task attempts to Azure Blob using its VM identity. DAG callbacks send success and terminal failure notifications when enabled, so retries do not send separate run emails. |
| A green deployment with the old image still running | The guest script now selects Bash explicitly and verifies the digest and service health. DAGs, dbt models and Airflow configuration are baked into the production image. The VM keeps a digest in its Compose environment. Rollback is a redeployment of a retained digest. |

## Data quality and operations

- [Model schema tests](dbt/models) check keys, nullability, relationships and accepted values. [Custom SQL tests](dbt/tests) check financial invariants, delivery timestamps, commission contract overlap and coverage, funnel ordering and aggregate outputs. Gold includes refund reconciliation views and an orphan-refund table for investigation.
- A failing error-level dbt test makes the build step fail and stops dependent models where dbt's graph permits. A dbt build publishes relations as it goes. Check the run output before treating the whole Gold layer as ready for reporting.
- Elementary keeps test and run metadata in the catalog's `elementary` schema. The GitHub report is a short-lived artifact. Review report content and access before publishing it.
- For a failed run, start with the first failed Airflow task, then use its attempt logs in the UI or `airflow-logs`. Local copies are retained. Scheduler and API-server logs are Docker service logs. Compare the source manifests and PostgreSQL checkpoints if a rerun processes fewer files than expected.
- Landing manifests describe the files processed by ingestion. Independent source totals, replay coverage and freshness should be reconciled separately. The daily build is not a replacement for source-side auditing.

## Security and hardening status

The production stack keeps the UI on loopback and restricts SSH with an NSG rule. Terraform assigns the VM identity access to Key Vault and Storage, and the Databricks access connector handles Unity Catalog storage access. Restrict Landing and Bronze to authorized operators because they can contain raw personal or location data.

The infrastructure still needs an end-to-end restricted network test before setting the ADLS firewall default to `Deny`. The current Terraform variable defaults to `Allow`; containers remain private and require authorization. The VM is a single host with a local PostgreSQL volume. Automated metadata backup and restore drills, short-lived AWS federation, distinct test and production dbt identities, log retention and an automated host-config rollout are follow-up work. Terraform rotates the generated dbt credential on an apply schedule, so its state and the corresponding GitHub secret need an owner and a rotation procedure.

## Documentation index

| File | What it covers |
| --- | --- |
| [Architecture](docs/architecture.md) | Source systems and platform layers. |
| [Azure infrastructure](docs/azure-infrastructure.md) | Azure resource relationships and the earlier provisioning notes. Use the current Terraform and this README for configuration defaults. |
| [Local development](docs/local-development.md) | Local Python checks and the development Compose stack. |
| [Deployment](docs/deployment.md) | Image and VM setup notes. Use the digest-based commands in this README for the current deployment flow. |
| [dbt project guide](dbt/README.md) | Model layers, environments and Airflow runtime integration. |

---

--- 
Link to the project brief: [Here](:https://github.com/coredataengineers/CDE-Capstone-Project-Cohort-3)