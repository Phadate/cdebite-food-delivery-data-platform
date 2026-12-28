{{ config(alias="fct_app_events", partition_by=['event_date']) }}

select
    event_id,
    session_id,
    user_id,
    order_id,
    restaurant_id,
    event_name,
    event_timestamp,
    promo_code,
    device_platform,
    app_version,
    city,
    cart_value,
    item_count,
    event_date,
    event_date_lisbon,
    current_timestamp() as gold_ingestion_timestamp
from {{ ref('int_s3__app_events') }}
