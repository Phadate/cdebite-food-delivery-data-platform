{{ config(alias="dim_promotions") }}

select
    campaign_promo_id,
    campaign_name,
    promo_code,
    discount_type,
    discount_value,
    min_order_subtotal,
    start_date,
    end_date,
    target_city,
    current_timestamp() as gold_ingestion_timestamp
from {{ ref('int_google_sheets__marketing_campaigns_promos') }}
