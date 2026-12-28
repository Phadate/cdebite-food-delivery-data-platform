# CDEBite business and modelling decisions

Use this log to decide which field or model answers a business question and what must be reconciled before reporting it. The [source profile](assessment/DATA_PROFILE_AND_MODEL_RECOMMENDATION.md) describes the earlier data sample. The dated figures in this log are comparison points for a matching input snapshot.

| Question | Use |
| --- | --- |
| What merchandise was sold or what did delivered orders cost customers? | Compare the two delivered-order measures in [GMV and delivered value](#9-gmv-delivered-value-and-delivery-kpis). |
| Which orders contributed revenue and how were refunds treated? | Use [payment and refund reconciliation](#10-payment-realized-revenue-and-refund-reconciliation). Check which payment-attempt rule a measure uses. |
| How did delivery or app activity change? | Use the delivery-stage model or the [session funnel](#12-app-funnel). Use Lisbon dates for local reporting. |
| Can we sign off this run? | Check [quality gates](#15-quality-gates) together with independent source and warehouse comparisons. |

## Confirmed source rules

- The scope is 12 source datasets across PostgreSQL, S3 and Google Sheets. [Bronze inventory](../dbt/models/staging/schema.yml)
- Restaurant names ending in `#1` or `#2` represent distinct restaurants. Use `restaurant_id` as the entity key. There is no separate brand grouping. [Restaurant dimension](../dbt/models/marts/dim_restaurants.sql)
- An item name can appear in multiple categories. Use the recorded `item_category` on each order item. [Order item fact](../dbt/models/marts/fct_order_items.sql)
- Google Sheets timestamps are interpreted as UTC. The 60-minute delivery threshold is an analytical convention. The source provides stage timestamps without a delivery SLA.

## 1. Production transformation ownership

Python writes source Parquet to ADLS Landing. Airflow runs dbt after all three source tasks succeed. dbt owns Bronze, Silver and Gold. The exploratory PySpark implementation was retired from the active pipeline. [Airflow DAG](../airflow/dags/cdebite_ingestion_dag.py) · [dbt project](../dbt/dbt_project.yml)

## 2. Catalogs and storage

| Target | Catalog | Authentication |
| --- | --- | --- |
| `dev` | `cdebite_dev` | Interactive user OAuth |
| `test` | `cdebite_test` | Service principal OAuth |
| `prod` | `cdebite_prod` | Service principal OAuth |

Each catalog has `bronze`, `silver`, `gold` and `elementary` schemas. Terraform sets a per-catalog ADLS managed root in the `metastore` container. The Bronze, Silver and Gold external locations exist. Separate schema-level storage roots and migration of existing tables to those containers are pending. [Profiles](../dbt/profiles.yml) · [Catalogs and schemas](../infra/databricks/catalogs.tf) · [External locations](../infra/databricks/main.tf)

## 3. UTC timestamps and Lisbon business dates

Keep source timestamps for order, event and shift timing. Use the derived `order_date_lisbon`, `event_date_lisbon` and `shift_date_lisbon` fields for local reporting. Daily city metrics and restaurant reporting months use Lisbon order dates. Monthly restaurant `active_days` currently counts distinct plain `order_date` values. [Order dates](../dbt/models/intermediate/int_postgres__orders.sql) · [Event dates](../dbt/models/marts/fct_app_events.sql) · [Shift dates](../dbt/models/marts/fct_courier_shifts.sql) · [Monthly restaurant performance](../dbt/models/marts/agg_restaurant_performance_monthly.sql)

`dim_date` starts at the earliest operational date across orders, events, GPS pings, shift starts and refund creation. It ends at the later of the last operational date and the last campaign end date. Campaign starts do not set its lower bound. Check Lisbon date coverage when reconciling events around midnight or daylight-saving transitions. [Date dimension](../dbt/models/marts/dim_date.sql)

## 4. Landing file identity

Landing Parquet is treated as immutable. The writer can reuse unchanged files or store changed content at a new path. It records paths, sizes and hashes in per-source manifests. Bronze scans Landing directories with `read_files()` and skips previously loaded paths on incremental runs. An in-place overwrite of an already loaded path falls outside this contract. [Landing writer](../src/ingestion/adls_loader.py) · [Bronze loader](../dbt/macros/landing_parquet.sql)

## 5. Model materialization

| Layer | Implementation |
| --- | --- |
| Bronze | Append-incremental Delta tables with file lineage. Schema changes are configured to fail. |
| Silver | Persisted Delta tables, with selected models using incremental merges. |
| Gold | Delta tables rebuilt on normal runs, plus explicit reporting views and the order KPI metric view. |

Gold preserves separate grains for orders, order items, payment attempts, refunds, app events and shifts. [Model defaults](../dbt/dbt_project.yml) · [Gold model schema](../dbt/models/marts/schema.yml)

## 6. Incremental processing

Silver merges orders, order items, payments, app events and GPS pings by their entity IDs. The incremental source reads Bronze rows at or after the last stored `_bronze_loaded_at`. Orders choose the latest source `updated_at` before breaking ties by Bronze load time. Several other models choose by load time. Replay tests should cover exact ordering ties and late rows with older business values. [Silver models](../dbt/models/intermediate)

PostgreSQL extraction uses update watermarks for users, restaurants, orders and payments. Couriers and order items use snapshots at extraction. Sheets are also snapshots. A fresh dbt build depends on the history retained in Landing. [PostgreSQL extractor](../src/ingestion/postgres_extractor.py) · [Sheets extractor](../src/ingestion/gsheets_extractor.py)

## 7. Commission contract history

Silver keeps the latest extraction for each `contract_id` and `effective_from` pair. Orders match contracts by restaurant and an inclusive effective window containing `order_date_lisbon`. User, restaurant and courier dimensions represent current attributes. [Silver contracts](../dbt/models/intermediate/int_google_sheets__restaurant_commission_contracts.sql) · [Gold contracts](../dbt/models/marts/dim_commission_contracts.sql) · [Order fact](../dbt/models/marts/fct_orders.sql)

Tests check unique contract versions, overlapping windows between distinct contract IDs, and exactly one contract per order. The overlap test does not compare two versions of the same contract ID. The order-coverage test can catch that case when an order matches both versions. [Version test](../dbt/tests/unique_restaurant_commission_contract_versions.sql) · [Overlap test](../dbt/tests/contracts_do_not_overlap.sql) · [Order coverage test](../dbt/tests/orders_match_one_effective_commission_contract.sql)

## 8. Promo eligibility and recorded discounts

The order fact keeps the recorded discount and exposes separate flags for the campaign date window, restaurant city and minimum subtotal. `All` is a valid city target. The date window is inclusive and uses the Lisbon order date. Missing checks are treated as false for final eligibility.

The expected discount is `least(subtotal_amount * 0.15, 7.00)` for eligible orders and zero otherwise, rounded to cents. Variance is the recorded discount less that expected amount, rounded to cents. The formula represents the observed checkout rule. Advertised campaign discount fields stay in the promotion dimension. The KPI view reports variance for orders with an ineligible promo code. [Order fact](../dbt/models/marts/fct_orders.sql) · [Promotion dimension](../dbt/models/marts/dim_promotions.sql) · [Order KPI view](../dbt/models/marts/mv_order_kpis.sql)

## 9. GMV, delivered value and delivery KPIs

| Measure | Current definition |
| --- | --- |
| Gross merchandise value | Merchandise subtotal before discount, summed over delivered orders in the KPI view. |
| Delivered order value net | Subtotal plus delivery fee less discount, summed over delivered orders in the KPI view. |
| Average order value | Net delivered order value divided by delivered order count. |
| Cancellation rate | Cancelled orders divided by all orders in the reporting slice. |
| Average delivery time | Average of the fact's whole-minute duration for delivered orders. |

The order fact exposes the GMV and net values on all orders. Apply the delivered-status filter when reconciling with the KPI view. Cash received and platform revenue have separate meanings. The delivery-stage fact calculates preparation, restaurant wait, courier transit and total minutes. Its late flag is true only above 60 minutes and null when there is no delivered timestamp. [Order fact](../dbt/models/marts/fct_orders.sql) · [Metric view](../dbt/models/marts/mv_order_kpis.sql) · [Delivery stage fact](../dbt/models/marts/fct_delivery_stage_times.sql)

## 10. Payment, realized revenue and refund reconciliation

- Payment detail stays at attempt grain. The payment reliability fact summarizes attempts per order and checks whether a single successful payment in a single currency matches the order total within one cent. [Payment attempts](../dbt/models/marts/fct_payment_attempts.sql) · [Payment reliability](../dbt/models/marts/fct_payment_reliability.sql)
- `fct_orders.commission_amount` applies the effective percentage to order subtotal when there is **any** successful attempt and the order is not cancelled. Otherwise commission is zero. [Order fact](../dbt/models/marts/fct_orders.sql)
- The KPI view marks an order realized when a payment flagged as the **latest attempt** succeeded. That gate has no separate order-status predicate. Realized platform revenue is commission plus delivery fee. Realized order contribution margin subtracts discounts and matched approved refunds. The margin ratio divides that contribution by realized platform revenue. The formula excludes courier costs, payment processing fees and other overhead. [Order KPI view](../dbt/models/marts/mv_order_kpis.sql)
- Refunds are at ticket grain. Approved refunds are aggregated by order before the KPI join. Refund reconciliation exposes matched and orphaned tickets, and the orphan table isolates approved refunds without an order. Those orphan amounts stay outside the order-based contribution calculation. [Refund fact](../dbt/models/marts/fct_refunds.sql) · [Refund reconciliation](../dbt/models/marts/v_refund_reconciliation.sql) · [Approved orphans](../dbt/models/marts/reconciliation_orphan_refunds.sql)

The Silver payment model ranks attempts inside its incremental input. An older attempt outside that batch can retain a previous `is_latest_attempt` flag. Verify uniqueness across batches before treating latest-attempt joins or realized metrics as fully reconciled. [Silver payments](../dbt/models/intermediate/int_postgres__payments.sql) · [Enriched orders](../dbt/models/marts/v_order_enriched.sql)

## 11. Courier shift matching

A delivered order matches by `courier_id` and an inclusive shift interval containing `delivered_at`. If multiple shifts match, the order fact picks the earliest start; there is no secondary tie-breaker for equal starts. The fact exposes `matched_shift_id` and a delivered-only `shift_matched_flag`.

The shift fact retains duration, hourly rate and peak bonus inputs. The courier daily aggregate joins daily deliveries to shift hours by courier and local date to calculate deliveries per hour. The current models do not allocate those costs to individual orders or include them in the KPI margin. [Order fact](../dbt/models/marts/fct_orders.sql) · [Shift fact](../dbt/models/marts/fct_courier_shifts.sql) · [Courier performance](../dbt/models/marts/agg_courier_performance_daily.sql)

## 12. App funnel

The stages are `app_opened`, `restaurant_viewed`, `item_added`, `checkout_started` and `order_placed`. The aggregate records whether each stage appeared in a session and groups sessions by their earliest Lisbon event date. It counts sessions with all five stages and separately counts sessions that placed an order without an opening event.

A separate test compares the earliest occurrence of adjacent stages when both are present. Equal timestamps pass. The aggregate measures observed stage reach; it does not filter sessions by strict stage order or impose an attribution window. [Daily funnel](../dbt/models/marts/agg_app_funnel_daily.sql) · [Funnel ordering test](../dbt/tests/app_funnel_timestamps_ordered.sql)

## 13. Promotion performance

The promo aggregate reports redemptions, discounts given, delivered GMV and average net delivered order value by promo. It compares those results with an overall average for delivered orders without a promo. These metrics describe observed differences. A control group or comparable baseline would be required for causal lift or ROI claims. [Promo aggregate](../dbt/models/marts/agg_promo_effectiveness.sql)

## 14. Personal and location data

Restrict raw personal and location data in Landing and Bronze. Silver user and courier projections omit direct contact details. Silver GPS omits latitude and longitude. Silver and Gold still retain source identifiers, city and related attributes, so they remain governed data. The published models do not implement GPS grids, route distance or ETA. [Silver users](../dbt/models/intermediate/int_postgres__users.sql) · [Silver couriers](../dbt/models/intermediate/int_postgres__couriers.sql) · [Silver GPS](../dbt/models/intermediate/int_s3__driver_gps_pings.sql) · [Gold users](../dbt/models/marts/dim_users.sql)

## 15. Quality gates

Schema tests cover required fields, uniqueness and selected relationships. Custom tests cover financial invariants, delivery durations and thresholds, contract overlap and order coverage, aggregate invariants and funnel stage timing. Error-level failures fail the dbt build. Relations are published during the build, so the test outcome is a run-level signal rather than an atomic release of Gold.

Independent source-to-target count parity and source freshness are outside the checked-in dbt test suite. Reconcile them separately using source totals, ingestion manifests and dbt results. [Silver tests](../dbt/models/intermediate/schema.yml) · [Gold tests](../dbt/models/marts/schema.yml) · [Custom SQL tests](../dbt/tests)

## 16. Schedule and freshness

Airflow schedules the batch at **09:00 Europe/Lisbon**, with one active run and no automatic catchup. dbt starts after all source tasks succeed. Daily freshness is an operating target and depends on successful upstream delivery and warehouse availability. The late-delivery measure is part of batch reporting. [Airflow DAG](../airflow/dags/cdebite_ingestion_dag.py)

## 17. Production compute

Airflow starts the dbt CLI on the Azure VM. The Databricks SQL warehouse performs the transformations. Terraform defines a 2X-Small serverless warehouse with one cluster and a 15-minute auto-stop. These are configuration defaults, subject to warehouse availability and deployment cost controls. [dbt runner](../src/ingestion/dbt_runner.py) · [SQL warehouse Terraform](../infra/databricks/main.tf)

## 18. Reporting surfaces

Gold provides facts, dimensions, reporting views, five aggregate models and the version-controlled `mv_order_kpis` metric view. The metric view uses the active target's Gold tables, joins restaurant dimensions and exposes plain and Lisbon order dates. Use the Lisbon field for business reporting. Dashboard publication and refresh are separate deployment checks. [Gold models](../dbt/models/marts) · [Metric view](../dbt/models/marts/mv_order_kpis.sql)

## 19. Elementary observability

The dbt project installs Elementary models into the target's `elementary` schema and runs package hooks. GitHub's test workflow uses Python 3.13 to generate and upload the HTML report. Airflow production runs `dbt build`, with task logs and DAG emails handled in Airflow. It has no HTML report generation step. [dbt project](../dbt/dbt_project.yml) · [Test workflow](../.github/workflows/dbt-ci.yml) · [Production Airflow](../airflow/docker-compose.production.yaml)

## Historical baseline and sign-off checks

The last run reference run recorded 15,500 orders, including 12,402 delivered and 1,098 cancelled. Delivered orders had €924,891.84 of pre-discount GMV and €947,295.75 of net delivered order value. The same reference recorded 4,283 promo orders, 662 refund tickets, 3,472 courier shifts, 15,500 app sessions and 77,490 app events. The shift match covered 2,327 delivered orders (18.8%). The reference also recorded 114 approved orphan refunds and five sessions with an order placed event and no app opened event. These are dated comparison figures. Current Azure parity has to be validated against the same input snapshot.

- Compare source and model counts, delivered GMV, net value and date spine coverage against the reference snapshot.
- Test a later payment attempt arriving in a subsequent incremental batch. Check that exactly one attempt is current and that realized metrics and reporting joins reflect it.
- Before any managed storage migration, verify the physical paths and reconcile a fresh test build in the intended ADLS containers.
