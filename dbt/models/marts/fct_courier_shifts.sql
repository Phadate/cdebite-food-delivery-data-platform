{{ config(alias="fct_courier_shifts") }}

select
    shift_id,
    courier_id,
    city,
    vehicle_type,
    shift_start_ts,
    shift_end_ts,
    to_date(shift_start_ts) as shift_date,
    to_date(from_utc_timestamp(shift_start_ts, 'Europe/Lisbon')) as shift_date_lisbon,
    shift_duration_hours,
    base_hourly_rate,
    peak_bonus_per_order,
    current_timestamp() as gold_ingestion_timestamp
from {{ ref('int_google_sheets__courier_shifts_incentives') }}
