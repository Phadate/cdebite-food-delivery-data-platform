{{ config(alias="bronze_s3_driver_gps_pings") }}
{{ landing_parquet('s3', 'driver_gps_pings') | trim }}
