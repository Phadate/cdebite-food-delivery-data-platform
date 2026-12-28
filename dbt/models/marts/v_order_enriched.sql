{{ config(alias="v_order_enriched", materialized="view") }}

select
    orders.order_id,
    orders.order_date,
    orders.order_date_lisbon,
    orders.order_status,
    orders.user_id,
    orders.restaurant_id,
    restaurants.restaurant_name,
    restaurants.cuisine_type,
    restaurants.city as restaurant_city,
    orders.courier_id,
    orders.promo_code,
    orders.campaign_promo_id,
    orders.subtotal_amount,
    orders.discount_amount,
    orders.is_promo_eligible,
    orders.is_valid_date,
    orders.is_valid_city,
    orders.is_above_min_subtotal,
    orders.expected_discount_applied_rule,
    orders.discount_variance,
    orders.delivery_fee,
    orders.total_amount,
    orders.gross_merchandise_value,
    orders.delivered_order_value_net,
    orders.shift_matched_flag,
    orders.commission_pct,
    orders.commission_amount,
    orders.delivery_duration_mins,
    payments.payment_method,
    payments.payment_status
from {{ ref('fct_orders') }} as orders
left join {{ ref('dim_restaurants') }} as restaurants
    on orders.restaurant_id = restaurants.restaurant_id
left join {{ ref('fct_payments') }} as payments
    on orders.order_id = payments.order_id
    and payments.is_latest_attempt = true
