# Platform architecture

Airflow runs source extraction on an Azure Linux VM. The extractors write raw files to ADLS Gen2. Databricks SQL runs the dbt models and Unity Catalog governs the resulting tables.

```mermaid
flowchart LR
    P["Supabase PostgreSQL"] --> I["Airflow source tasks on Azure VM"]
    S["AWS S3 Parquet"] --> I
    G["Google Sheets"] --> I
    K["Azure Key Vault"] -. runtime secrets .-> I
    A["AWS Systems Manager"] -. PostgreSQL credential .-> I
    I --> L["ADLS Landing and source manifests"]
    I -. task logs .-> O["ADLS airflow-logs"]
    L --> B["dbt staging / Bronze"]
    B --> V["dbt intermediate / Silver"]
    V --> M["dbt marts / Gold"]
    B -. run metadata .-> E["Elementary"]
    V -. run metadata .-> E
    M -. run metadata .-> E
    M --> R["Databricks SQL reporting"]
```

## Sources and the daily run

- Supabase provides users, restaurants, orders, order items, payments and couriers. Users, restaurants, orders and payments use update watermarks. Couriers and order items are read as snapshots.
- S3 supplies partitioned app events and driver GPS Parquet files. The extractor checks metadata to reuse unchanged objects and writes changed objects to new Landing paths.
- Google Sheets provides courier shifts and incentives, support refunds and disputes, restaurant commission contracts, and marketing promotions. Each configured spreadsheet is read as a snapshot.

The [ingestion DAG](../airflow/dags/cdebite_ingestion_dag.py) starts at 09:00 Europe/Lisbon and allows one active run. The three source tasks have no dependencies on each other. Each commits its ADLS manifest before the dbt task can start. PostgreSQL checkpoints live in ADLS and advance after its manifest commits. Retries reuse the same source handoff. Bronze loads by file path, while the manifests serve as run records.

## Storage and model ownership

| Layer | What it contains |
| --- | --- |
| Landing | Raw Parquet, manifests, source metadata and PostgreSQL checkpoints. Python writes this layer. |
| Bronze | Source-aligned Delta tables with file lineage. dbt adds newly seen paths. |
| Silver | Typed, standardized tables with key-based deduplication. Large mutable models use incremental merges. |
| Gold | Order, event, delivery, payment and refund facts; business dimensions; reports and a metric view. |
| Elementary | dbt run and test metadata in the active catalog. |

The workspace uses `cdebite_dev`, `cdebite_test` and `cdebite_prod`. Each has its own managed ADLS path under the `metastore` container. The physical `bronze`, `silver` and `gold` containers also have external locations. The checked-in schemas inherit their catalog's managed root. Changing schema roots affects new tables and leaves existing tables in place. [Catalog configuration](../infra/databricks/catalogs.tf) · [External locations](../infra/databricks/main.tf)

## Runtime and access

Production Airflow runs on one VM with Redis for Celery and PostgreSQL for metadata. Its system-assigned identity reads Key Vault and accesses ADLS. Databricks reads Landing using a Unity Catalog external location backed by the access connector's managed identity. The dbt principal needs the Databricks SQL entitlement, access to the warehouse and Unity Catalog grants, including `READ FILES` on Landing. The Azure storage role and Unity Catalog grants protect different parts of that path.

The developer profile uses interactive OAuth. GitHub's test job and Airflow's production build use service principal OAuth. GitHub CD uses a separate Azure identity to deploy the Docker image to the VM.

See [infrastructure](azure-infrastructure.md), [deployment](deployment.md) and the [local business decision log](decision.md) for operational details and metric definitions.
