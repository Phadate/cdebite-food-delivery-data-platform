{{ config(alias="agg_promo_effectiveness") }}

with campaign_metrics as (
    select
        orders.campaign_promo_id,
        promotions.campaign_name,
        orders.promo_code,
        count(*) as redemptions,
        sum(orders.discount_amount) as discount_given,
        sum(case when orders.order_status = 'delivered' then orders.gross_merchandise_value end) as promo_gmv,
        round(avg(case when orders.order_status = 'delivered' then orders.delivered_order_value_net end), 2) as avg_order_value_promo
    from {{ ref('fct_orders') }} as orders
    left join {{ ref('dim_promotions') }} as promotions
        on orders.promo_code = promotions.promo_code
    where orders.promo_code is not null
    group by orders.campaign_promo_id, promotions.campaign_name, orders.promo_code
),

baseline as (
    select round(avg(delivered_order_value_net), 2) as avg_order_value_baseline
    from {{ ref('fct_orders') }}
    where order_status = 'delivered'
        and promo_code is null
)

select campaign_metrics.*, baseline.avg_order_value_baseline
from campaign_metrics
cross join baseline
