{{ config(alias="stg_postgres__restaurants") }}
{{ latest_by_key(ref('stg_postgres__restaurants'), ['restaurant_id'], ['updated_at', '_ingested_at'], ['restaurant_id', 'restaurant_name', 'cuisine_type', 'city', 'avg_prep_time_mins', 'is_active', 'created_at', 'updated_at', '_ingested_at', '_source_file_path', '_bronze_loaded_at']) }}
