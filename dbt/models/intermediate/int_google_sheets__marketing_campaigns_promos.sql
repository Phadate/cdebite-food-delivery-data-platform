{{ config(alias="stg_google_sheets__marketing_campaigns_promos") }}

with latest_promotion as (
    select *
    from {{ ref('stg_google_sheets__marketing_campaigns_promos') }}
    qualify row_number() over (
        partition by campaign_promo_id
        order by _bronze_loaded_at desc
    ) = 1
)

select
    campaign_promo_id,
    trim(campaign_name) as campaign_name,
    lower(trim(promo_code)) as promo_code,
    lower(trim(discount_type)) as discount_type,
    cast(discount_value as decimal(10, 2)) as discount_value,
    cast(min_order_subtotal as decimal(10, 2)) as min_order_subtotal,
    date_add(date'1899-12-30', cast(start_date as int)) as start_date,
    date_add(date'1899-12-30', cast(end_date as int)) as end_date,
    initcap(lower(trim(target_city))) as target_city,
    _ingested_at,
    _source_file_path,
    _bronze_loaded_at
from latest_promotion
