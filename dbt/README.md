# CDEBite dbt project

This is the sole SQL transformation project for Azure Databricks. dbt staging models load immutable Landing Parquet files into Bronze Delta tables; intermediate models persist curated Silver Delta tables; marts build Gold facts, dimensions, aggregates, views, and the order metric view. Elementary writes observability metadata to the restricted `elementary` schema.

The project covers the owner-confirmed 12 source datasets. Raw PII remains in restricted Bronze; Silver and Gold exclude direct names, emails, phone numbers, and exact GPS coordinates. UTC timestamps are preserved, with Lisbon business dates derived for reporting. The commission contract history, promotion eligibility, paid commission, net order value, merchandise GMV, app funnel, and refund reconciliation rules are implemented in SQL and tested.

## Environment targets

- `dev` uses interactive user OAuth and writes to the Bronze, Silver, Gold, and Elementary schemas in `cdebite_dev`.
- `test` uses service principal OAuth and writes to the Bronze, Silver, Gold, and Elementary schemas in `cdebite_test`.
- `prod` uses service principal OAuth and writes to the Bronze, Silver, Gold, and Elementary schemas in `cdebite_prod`.

Copy `.env.example` to `.env` for local workspace and warehouse settings. Do not add secrets to `.env.example` or commit `.env`. Local development uses interactive user OAuth. The GitHub integration build receives the service principal credentials from the protected `test` environment. Production Airflow retrieves its Databricks credentials from Azure Key Vault at task runtime.

## Airflow production secrets and executor

The production Compose overlay enables Airflow's Azure Key Vault secrets backend on every Airflow component and authenticates with the VM's system-assigned managed identity. Terraform already assigns that identity `Key Vault Secrets User` on the vault and `Storage Blob Data Contributor` on the storage account; the vault private endpoint and DNS link are also defined there. The production containers clear Azure service-principal environment variables so `DefaultAzureCredential` uses the VM identity. Set `AZURE_KEY_VAULT_URL` and `AZURE_KEY_VAULT_NAME` in the protected VM Compose environment, and ensure the VM can resolve and reach the private vault endpoint and managed identity endpoint.

Create the following Key Vault secrets. Airflow's config backend uses the `airflow-config` prefix, and config names map underscores to hyphens:

| Key Vault secret | Value / use |
| --- | --- |
| `airflow-config-fernet-key` | Airflow Fernet key |
| `airflow-config-sql-alchemy-conn` | `postgresql+psycopg://airflow:<URL-safe-password>@postgres/airflow` |
| `airflow-config-jwt-secret` | Airflow API authentication JWT secret |
| `airflow-config-api-secret-key` | Shared Airflow API secret key |
| `airflow-postgres-password` | Same URL-safe password embedded in the SQLAlchemy connection; fetched by the VM startup script into a root-only `/run` file for the Postgres container |
| `airflow-variables-admin-password` | Initial Airflow admin password, read only when the init container creates the admin account |
| `airflow-variables-databricks-client-id` | Databricks service principal client ID |
| `airflow-variables-databricks-client-secret` | Databricks service principal secret |
| `airflow-variables-aws-credentials` | JSON object containing `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, and optional `AWS_SESSION_TOKEN` for the AWS S3 and SSM source calls |
| `airflow-connections-airflow-logs` | Airflow connection JSON with `conn_type` set to `wasb` and `login` set to the storage account name; leave credentials empty for VM managed identity |
| `airflow-variables-alert-email-to` | Email address that receives one notification per completed DAG run |
| `airflow-variables-alert-email-from` | Verified sender address for run notifications |
| `airflow-connections-smtp-default` | SMTP connection JSON containing the mail host, port, login, auth fields, and TLS settings |
| `google-service-account-json` | Google Sheets service account JSON, fetched directly by the extractor |

The Airflow DB URI and `airflow-postgres-password` must agree. Use a URL-safe generated password to avoid URI escaping errors. Do not put these values in VM `.env` or `.env.production`. Terraform provisions the Entra app registration and service principal, creates a one-year OAuth client secret, and writes the client ID and secret to the two Databricks Key Vault variables above. Because Terraform must manage that generated credential, the secret is also present in Terraform state; restrict access to the remote state storage account and never expose state files or plan artifacts. The VM startup script uses managed identity and Azure CLI to fetch only the Postgres container password into `/run`; Airflow reads its own Fernet, SQLAlchemy, JWT, API, admin, AWS, and Databricks values directly through the Key Vault backend. The Google Sheets extractor also reads its service account directly from Key Vault. The backend supports `airflow-connections-<connection-id>` for any future Airflow connections. Supabase's database login remains sourced from the AWS SSM SecureString as designed; the AWS access credentials needed to read SSM and S3 are now fetched from the Airflow Key Vault Variable at task runtime.

Apply the Azure infrastructure root first so it creates the Entra identity and publishes its application ID in remote state. Then apply `infra/databricks`; it reads that ID from the Azure state, registers the identity in the workspace, and grants the configured warehouse, catalog, schema, and external-location permissions. Terraform rotates the secret after 330 days, with a one-year credential lifetime, when the Azure infrastructure root is applied. Schedule that apply before expiry; Terraform does not run itself on the rotation date.

The production storage Terraform adds a private `airflow-logs` container; apply that storage change before enabling the new Airflow image. Airflow's Azure Blob task handler writes each task attempt there under the `airflow/` prefix, and retains the local copy for recovery. Ingestion logger messages and dbt CLI output are part of their Airflow task log files, so PostgreSQL, S3, Google Sheets, ADLS uploads, and dbt runs can be inspected per task and attempt. The VM managed identity already has storage data access. This is task-level log retention; scheduler/API/DAG-processor service output remains in Docker's local logs, which Compose rotates, and is not shipped to Blob by this handler.

No age-based log deletion is configured. The storage account's seven-day blob soft-delete window is for recovery after deletion, not automatic log expiry. Choose a log-retention period before adding a lifecycle deletion policy.

The DAG sends one email after each normal success or final failure using the Key Vault `smtp_default` connection and the configured recipient/sender variables. It does not send one message per task retry. Airflow invokes these callbacks after the run state changes; callbacks are not triggered when a run is manually marked successful or failed in the UI/CLI.

`AIRFLOW_EMAIL_AUTH_TYPE` in `.env.production` defaults to `basic`. Set it to `oauth2` for mail providers that require XOAUTH2; store the provider's client ID, client secret, tenant, and scope in the SMTP connection's `extra` JSON. The sender must be authorized by the mail provider. Configure the actual recipient, sender, and SMTP connection before enabling production notifications.

The production overlay uses CeleryExecutor with one worker and Redis as an internal, non-published broker. Local Compose remains on LocalExecutor. The worker uses the same image and dependencies as the scheduler so dbt can run there. This separates task execution into a worker process but still runs all services on one VM; it does not provide host-level high availability. AWS SSM remains the existing external source for Supabase PostgreSQL credentials, and boto3 continues to use its AWS credential chain for SSM and S3 access.

## Local development

```bash
uv sync --locked --all-groups
uv run dbt deps --project-dir dbt --profiles-dir dbt
uv run dbt debug --project-dir dbt --profiles-dir dbt --target dev
uv run dbt build --project-dir dbt --profiles-dir dbt --target dev
uv run edr report --project-dir dbt --profiles-dir dbt --profile-target dev --project-profile-target dev
```

Validate changes in `test` and promote them to `prod` after confirming the expected results.

The local static checks are:

```bash
uv run sqlfluff lint --config .sqlfluff --ignore templating dbt/models dbt/macros dbt/tests
uv run dbt parse --project-dir dbt --profiles-dir dbt
```

The pull request workflow runs static checks and dbt parsing. The dbt integration workflow builds only `cdebite_test` with service principal OAuth. Airflow writes each source extract directly to ADLS landing, commits its manifest, then runs production dbt after all three source tasks succeed; GitHub Actions does not run production models.
