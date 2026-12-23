{{ config(alias="stg_postgres__couriers") }}
{{ latest_by_key(ref('stg_postgres__couriers'), ['courier_id'], ['created_at', '_ingested_at'], ['courier_id', 'city', 'vehicle_type', 'created_at', '_ingested_at', '_source_file_path', '_bronze_loaded_at']) }}
