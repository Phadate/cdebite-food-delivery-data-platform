{{ config(alias="bronze_postgres_order_items") }}
{{ landing_parquet('postgres', 'order_items') | trim }}
