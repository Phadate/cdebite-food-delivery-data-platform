{{ config(alias="stg_google_sheets__courier_shifts_incentives") }}
{{ latest_by_key(
    ref('stg_google_sheets__courier_shifts_incentives'),
    ['shift_id'],
    ['_ingested_at'],
    ['shift_id', 'courier_id', 'city', 'vehicle_type', 'shift_start_ts', 'shift_end_ts', 'base_hourly_rate', 'peak_bonus_per_order', '_ingested_at', '_source_file_path', '_bronze_loaded_at']
) }}
