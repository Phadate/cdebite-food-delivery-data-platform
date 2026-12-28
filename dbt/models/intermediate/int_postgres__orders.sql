{{ config(alias="stg_postgres__orders", materialized="incremental", incremental_strategy="merge", unique_key="order_id") }}

with source_rows as (
    select *
    from {{ ref('stg_postgres__orders') }}
    {% if is_incremental() %}
    where _bronze_loaded_at >= (
        select coalesce(max(_bronze_loaded_at), timestamp'1900-01-01 00:00:00')
        from {{ this }}
    )
    {% endif %}
),

latest_order as (
    select *
    from source_rows
    qualify row_number() over (
        partition by order_id
        order by updated_at desc nulls last, _bronze_loaded_at desc
    ) = 1
)

select
    order_id,
    user_id,
    restaurant_id,
    courier_id,
    lower(trim(promo_code)) as promo_code,
    lower(trim(order_status)) as order_status,
    subtotal_amount,
    delivery_fee,
    discount_amount,
    total_amount,
    placed_at,
    preparing_at,
    picked_up_at,
    delivered_at,
    cancelled_at,
    updated_at,
    to_date(placed_at) as order_date,
    to_date(from_utc_timestamp(placed_at, 'Europe/Lisbon')) as order_date_lisbon,
    cast(round((unix_timestamp(delivered_at) - unix_timestamp(placed_at)) / 60.0) as int) as delivery_duration_mins,
    case
        when subtotal_amount + delivery_fee - discount_amount = total_amount then true
        else false
    end as is_total_valid,
    _ingested_at,
    _source_file_path,
    _bronze_loaded_at
from latest_order
