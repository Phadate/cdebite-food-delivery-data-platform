{{ config(alias="bronze_postgres_restaurants") }}
{{ landing_parquet('postgres', 'restaurants') | trim }}
