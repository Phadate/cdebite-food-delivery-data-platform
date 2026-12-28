# Current architecture and target comparison

The implemented route is source systems to ADLS Landing to Databricks-managed Bronze, Silver and Gold. Airflow coordinates the batch; GitHub Actions publishes and deploys the Airflow image. The [architecture guide](../architecture.md) describes the supported flow.

```mermaid
flowchart LR
    Sources["PostgreSQL / S3 / Google Sheets"] --> VM["Airflow VM: Celery, Redis, PostgreSQL"]
    VM --> Raw["ADLS Landing + manifests"]
    Raw --> SQL["Databricks SQL executes dbt"]
    SQL --> UC["Unity Catalog Bronze / Silver / Gold"]
    UC --> Disk["ADLS metastore container"]
    VM --> Logs["ADLS airflow-logs"]
    GH["GitHub Actions"] --> Registry["Docker Hub"]
    Registry --> VM
```

## Where each component sits

| Area | Implemented design |
| --- | --- |
| Landing handoff | Source tasks write Parquet directly to ADLS and commit per-source manifests. |
| Transformations | dbt on Databricks SQL builds managed Delta tables, views and a KPI metric view. |
| Environment layout | Dev, test and prod use distinct catalogs in one workspace, with separate managed paths in the ADLS `metastore` container. |
| Airflow runtime | Production uses CeleryExecutor, a local PostgreSQL metadata volume and Redis on one Azure VM. |
| Logging and alerts | Azure Blob task logs plus local log retention and DAG success or final-failure email. |
| Identity | VM managed identity for Azure runtime calls, access connector for Databricks storage, dev browser OAuth, service principal OAuth for automated dbt, separate Azure OIDC for CD. |
| Network | Private DNS and endpoint resources, restricted SSH and a loopback Airflow UI. |
| Registry | Docker Hub with SHA tags and digest deployments. |

The repository separates [Azure infrastructure](../infra/terraform) from [Databricks configuration](../infra/databricks). The second root reads the Azure state.
