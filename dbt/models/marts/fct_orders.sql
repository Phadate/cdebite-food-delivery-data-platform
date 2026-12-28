{{ config(alias="fct_orders") }}

with successful_orders as (
    select order_id, max(case when lower(payment_status) = 'succeeded' then 1 else 0 end) = 1 as has_succeeded_payment
    from {{ ref('int_postgres__payments') }}
    group by order_id
),
order_promotion as (
    select
        orders.*,
        promotions.campaign_promo_id,
        promotions.discount_type,
        promotions.discount_value,
        promotions.start_date,
        promotions.end_date,
        promotions.target_city,
        promotions.min_order_subtotal,
        restaurants.city as restaurant_city
    from {{ ref('int_postgres__orders') }} as orders
    left join {{ ref('dim_promotions') }} as promotions
        on orders.promo_code = promotions.promo_code
    left join {{ ref('dim_restaurants') }} as restaurants
        on orders.restaurant_id = restaurants.restaurant_id
),
order_eligibility as (
    select
        *,
        case when promo_code is not null then order_date_lisbon between start_date and end_date end as is_valid_date,
        case when promo_code is not null then target_city = 'All' or restaurant_city = target_city end as is_valid_city,
        case when promo_code is not null then subtotal_amount >= min_order_subtotal end as is_above_min_subtotal
    from order_promotion
),
order_contract as (
    select
        orders.*,
        contracts.commission_pct
    from order_eligibility as orders
    left join {{ ref('dim_commission_contracts') }} as contracts
        on orders.restaurant_id = contracts.restaurant_id
        and orders.order_date_lisbon between contracts.effective_from and contracts.effective_to
),
with_payment as (
    select
        orders.*,
        coalesce(payments.has_succeeded_payment, false) as has_succeeded_payment
    from order_contract as orders
    left join successful_orders as payments using (order_id)
),
with_shift as (
    select
        orders.*,
        shifts.shift_id as matched_shift_id,
        shifts.shift_id is not null as shift_matched_flag
    from with_payment as orders
    left join {{ ref('int_google_sheets__courier_shifts_incentives') }} as shifts
        on orders.order_status = 'delivered'
        and orders.courier_id = shifts.courier_id
        and orders.delivered_at between shifts.shift_start_ts and shifts.shift_end_ts
    qualify row_number() over (partition by orders.order_id order by shifts.shift_start_ts asc nulls last) = 1
)
select
    order_id,
    user_id,
    restaurant_id,
    courier_id,
    promo_code,
    campaign_promo_id,
    order_status,
    subtotal_amount,
    delivery_fee,
    discount_amount,
    total_amount,
    case when coalesce(is_valid_date, false) and coalesce(is_valid_city, false)
        and coalesce(is_above_min_subtotal, false) then true else false end as is_promo_eligible,
    is_valid_date,
    is_valid_city,
    is_above_min_subtotal,
    round(case when coalesce(is_valid_date, false) and coalesce(is_valid_city, false)
        and coalesce(is_above_min_subtotal, false)
        then least(subtotal_amount * 0.15, 7.00) else 0.00 end, 2) as expected_discount_applied_rule,
    round(discount_amount - case when coalesce(is_valid_date, false) and coalesce(is_valid_city, false)
        and coalesce(is_above_min_subtotal, false)
        then least(subtotal_amount * 0.15, 7.00) else 0.00 end, 2) as discount_variance,
    commission_pct,
    case when has_succeeded_payment and order_status <> 'cancelled'
        then round(subtotal_amount * commission_pct / 100, 2) else 0.00 end as commission_amount,
    subtotal_amount as gross_merchandise_value,
    subtotal_amount + delivery_fee - discount_amount as delivered_order_value_net,
    has_succeeded_payment,
    matched_shift_id,
    case when order_status = 'delivered' then shift_matched_flag else null end as shift_matched_flag,
    placed_at,
    preparing_at,
    picked_up_at,
    delivered_at,
    cancelled_at,
    updated_at,
    order_date,
    order_date_lisbon,
    delivery_duration_mins,
    is_total_valid,
    current_timestamp() as gold_ingestion_timestamp
from with_shift
