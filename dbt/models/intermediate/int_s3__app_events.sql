{{ config(alias="stg_s3__app_events") }}
{{ latest_by_key(ref('stg_s3__app_events'), ['event_id'], ['ingested_at', 'event_timestamp'], ['event_id', 'session_id', 'user_id', 'order_id', 'restaurant_id', 'event_name', 'event_timestamp', 'ingested_at', 'promo_code', 'device_platform', 'app_version', 'city', 'event_properties', '_source_file_path', '_bronze_loaded_at']) }}
