# Architecture

CDEBite uses a multi-source ingestion and dimensional analytics architecture.

## Data sources

- Supabase PostgreSQL transactional tables.
- AWS S3 partitioned app-event and courier-GPS Parquet data.
- Google Sheets operational and commercial trackers.

## Platform layers

1. Raw ingestion writes source data to Azure ADLS Gen2.
2. dbt models clean and standardize source data.
3. Intermediate models reconcile and enrich entities.
4. Mart models serve analytics and reporting use cases.
5. Apache Airflow orchestrates ingestion and transformation workflows.

Detailed infrastructure setup is documented in [Azure infrastructure](azure-infrastructure.md).
