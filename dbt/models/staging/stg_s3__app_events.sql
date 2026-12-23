{{ config(alias="bronze_s3_app_events") }}
{{ landing_parquet('s3', 'app_events') | trim }}
