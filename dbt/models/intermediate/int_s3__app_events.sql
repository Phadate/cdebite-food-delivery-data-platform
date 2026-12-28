{{ config(alias="stg_s3__app_events", materialized="incremental", incremental_strategy="merge", unique_key="event_id") }}

with source_rows as (
    select *
    from {{ ref('stg_s3__app_events') }}
    {% if is_incremental() %}
    where _bronze_loaded_at >= (
        select coalesce(max(_bronze_loaded_at), timestamp'1900-01-01 00:00:00')
        from {{ this }}
    )
    {% endif %}
),

latest_event as (
    select *
    from source_rows
    qualify row_number() over (
        partition by event_id
        order by _bronze_loaded_at desc
    ) = 1
),

parsed_event as (
    select
        *,
        from_json(event_properties, 'cart_value DOUBLE, item_count BIGINT') as parsed_properties
    from latest_event
)

select
    event_id,
    session_id,
    user_id,
    order_id,
    restaurant_id,
    event_name,
    event_timestamp,
    lower(trim(promo_code)) as promo_code,
    lower(trim(device_platform)) as device_platform,
    app_version,
    initcap(lower(trim(city))) as city,
    parsed_properties.cart_value as cart_value,
    parsed_properties.item_count as item_count,
    to_date(event_timestamp) as event_date,
    to_date(from_utc_timestamp(event_timestamp, 'Europe/Lisbon')) as event_date_lisbon,
    ingested_at,
    _source_file_path,
    _bronze_loaded_at
from parsed_event
