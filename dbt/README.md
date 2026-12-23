# CDEBite dbt project

This project adopts the `staging → intermediate → marts` organization used by [fountainspace/cdc_modelling](https://github.com/fountainspace/cdc_modelling), while retaining this platform's medallion mapping: dbt `staging` models are Bronze, dbt `intermediate` models are Silver, and dbt `marts` are Gold. Bronze models read immutable Landing Parquet with Databricks SQL `read_files`, write Delta tables, and append only source files whose full ADLS file path is not already present. Silver intermediate views keep the latest extracted record per entity key and expose source-file lineage. Gold currently contains three facts: `fct_payment_reliability` and `fct_delivery_stage_times` at one row per order, plus `fct_payment_attempts` at one row per payment attempt. They support operational analysis without claiming contribution margin or imposing a late-delivery threshold. Bronze and Silver models use explicit legacy aliases to keep existing Unity Catalog relation names stable.

The model inventory covers the owner-confirmed 12 datasets: six PostgreSQL entities, two S3 datasets, and four Google Sheets. User/courier direct identifiers and precise order/restaurant/GPS coordinates are omitted from Silver; raw Bronze remains sensitive and must have restricted Unity Catalog access. Google Sheets timestamps are UTC per the owner; spreadsheet serial values still need explicit typed conversion before timestamp analytics.

## Local checks

The profile defaults to interactive Databricks OAuth for development. It contains no credentials; host, SQL warehouse HTTP path, catalog, and the Azure storage account come from environment variables. `.env.example` lists the variable names. For an unattended profile, select `service` and provide a Databricks service-principal token through `DATABRICKS_TOKEN`.

```bash
uv sync --locked --all-groups
uv run sqlfluff lint --config .sqlfluff --ignore templating dbt/models dbt/macros dbt/tests
uv run dbt parse --project-dir dbt --profiles-dir dbt
```

SQLFluff checks SQL across all dbt model, macro, and test directories using the Databricks dialect. Jinja templating errors are ignored so local lint does not need runtime values or credentials; `dbt parse` separately validates the dbt project and its templates without connecting to Databricks. `dbt compile` and `dbt build` require a reachable SQL warehouse and access to the existing `cdebite-landing` external location. The execution identity needs `USE CATALOG` on `cdebite`, `USE SCHEMA` plus `CREATE TABLE` on `bronze`, `USE SCHEMA` plus `CREATE VIEW` on `silver`, and `READ FILES` on the Landing external location.

After access and the development warehouse are confirmed, run:

```bash
uv run dbt build --project-dir dbt --profiles-dir dbt --target dev
```

This creates or updates managed Delta tables in `cdebite.bronze` from `models/staging`, Silver views in `cdebite.silver` from `models/intermediate`, and Gold tables in `cdebite.gold` from `models/marts`, then runs the configured tests. Broader dimensional marts, contribution margin, promotion attribution and SLA classifications still require agreed business rules.
