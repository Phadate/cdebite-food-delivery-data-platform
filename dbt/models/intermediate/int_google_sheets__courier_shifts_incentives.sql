{{ config(alias="stg_google_sheets__courier_shifts_incentives") }}

with latest_shift as (
    select *
    from {{ ref('stg_google_sheets__courier_shifts_incentives') }}
    qualify row_number() over (
        partition by shift_id
        order by _bronze_loaded_at desc
    ) = 1
),

normalized as (
    select
        shift_id,
        courier_id,
        initcap(lower(trim(city))) as city,
        lower(trim(vehicle_type)) as vehicle_type,
        timestamp_seconds(cast(round((cast(shift_start_ts as double) - 25569) * 86400) as bigint)) as shift_start_ts,
        timestamp_seconds(cast(round((cast(shift_end_ts as double) - 25569) * 86400) as bigint)) as shift_end_ts,
        cast(base_hourly_rate as decimal(10, 2)) as base_hourly_rate,
        cast(peak_bonus_per_order as decimal(10, 2)) as peak_bonus_per_order,
        _ingested_at,
        _source_file_path,
        _bronze_loaded_at
    from latest_shift
)

select
    *,
    round((unix_timestamp(shift_end_ts) - unix_timestamp(shift_start_ts)) / 3600.0, 2) as shift_duration_hours
from normalized
