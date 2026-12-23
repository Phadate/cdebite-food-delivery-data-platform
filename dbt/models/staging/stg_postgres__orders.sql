{{ config(alias="bronze_postgres_orders") }}
{{ landing_parquet('postgres', 'orders') | trim }}
