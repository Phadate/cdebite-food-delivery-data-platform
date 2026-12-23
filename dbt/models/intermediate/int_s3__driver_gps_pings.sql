{{ config(alias="stg_s3__driver_gps_pings") }}
{{ latest_by_key(ref('stg_s3__driver_gps_pings'), ['ping_id'], ['received_at', 'ping_timestamp'], ['ping_id', 'courier_id', 'order_id', 'ping_timestamp', 'received_at', 'speed_kmh', 'heading_deg', 'accuracy_m', 'courier_status', 'battery_pct', '_source_file_path', '_bronze_loaded_at']) }}
