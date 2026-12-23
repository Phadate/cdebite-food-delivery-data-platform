{{ config(alias="bronze_postgres_couriers") }}
{{ landing_parquet('postgres', 'couriers') | trim }}
