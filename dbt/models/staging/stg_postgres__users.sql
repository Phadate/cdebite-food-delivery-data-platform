{{ config(alias="bronze_postgres_users") }}
{{ landing_parquet('postgres', 'users') | trim }}
