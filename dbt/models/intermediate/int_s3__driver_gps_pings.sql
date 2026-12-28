{{ config(alias="stg_s3__driver_gps_pings", materialized="incremental", incremental_strategy="merge", unique_key="ping_id") }}

with source_rows as (
    select *
    from {{ ref('stg_s3__driver_gps_pings') }}
    {% if is_incremental() %}
    where _bronze_loaded_at >= (
        select coalesce(max(_bronze_loaded_at), timestamp'1900-01-01 00:00:00')
        from {{ this }}
    )
    {% endif %}
),

latest_ping as (
    select *
    from source_rows
    qualify row_number() over (
        partition by ping_id
        order by _bronze_loaded_at desc
    ) = 1
)

select
    ping_id,
    courier_id,
    order_id,
    ping_timestamp,
    received_at,
    speed_kmh,
    heading_deg,
    accuracy_m,
    courier_status,
    battery_pct,
    to_date(ping_timestamp) as ping_date,
    _source_file_path,
    _bronze_loaded_at
from latest_ping
