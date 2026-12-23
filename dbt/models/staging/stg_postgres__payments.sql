{{ config(alias="bronze_postgres_payments") }}
{{ landing_parquet('postgres', 'payments') | trim }}
