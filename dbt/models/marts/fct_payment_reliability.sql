{{ config(alias="fct_payment_reliability") }}

with attempts_by_order as (
    select
        order_id,
        count(*) as payment_attempt_count,
        sum(case when lower(payment_status) = 'succeeded' then 1 else 0 end) as successful_attempt_count,
        sum(case when lower(payment_status) = 'failed' then 1 else 0 end) as failed_attempt_count,
        sum(case when lower(payment_status) not in ('succeeded', 'failed') then 1 else 0 end) as unknown_status_attempt_count,
        count(distinct currency) as payment_currency_count,
        max(currency) as payment_currency,
        sum(
            case
                when lower(payment_status) = 'succeeded'
                    then cast(amount as decimal(18, 2))
                else cast(0 as decimal(18, 2))
            end
        ) as successful_payment_amount,
        min(created_at) as first_payment_attempt_at,
        max(created_at) as last_payment_attempt_at
    from {{ ref('int_postgres__payments') }}
    group by order_id
),

orders_with_city as (
    select
        orders.order_id,
        to_date(orders.placed_at) as order_date,
        to_date(from_utc_timestamp(orders.placed_at, 'Europe/Lisbon')) as order_date_lisbon,
        orders.placed_at,
        orders.order_status,
        orders.restaurant_id,
        restaurants.city as restaurant_city,
        orders.total_amount,
        attempts.payment_attempt_count,
        attempts.successful_attempt_count,
        attempts.failed_attempt_count,
        attempts.unknown_status_attempt_count,
        attempts.payment_currency_count,
        attempts.payment_currency,
        attempts.successful_payment_amount,
        attempts.first_payment_attempt_at,
        attempts.last_payment_attempt_at
    from {{ ref('int_postgres__orders') }} as orders
    left join {{ ref('int_postgres__restaurants') }} as restaurants
        on orders.restaurant_id = restaurants.restaurant_id
    left join attempts_by_order as attempts
        on orders.order_id = attempts.order_id
)

select
    order_id,
    order_date,
    order_date_lisbon,
    placed_at,
    order_status,
    restaurant_id,
    restaurant_city,
    cast(total_amount as decimal(18, 2)) as order_total_amount,
    coalesce(payment_attempt_count, 0) as payment_attempt_count,
    coalesce(successful_attempt_count, 0) as successful_attempt_count,
    coalesce(failed_attempt_count, 0) as failed_attempt_count,
    coalesce(unknown_status_attempt_count, 0) as unknown_status_attempt_count,
    coalesce(payment_currency_count, 0) as payment_currency_count,
    case when payment_currency_count = 1 then payment_currency end as payment_currency,
    case when payment_currency_count = 1 then successful_payment_amount end as successful_payment_amount,
    first_payment_attempt_at,
    last_payment_attempt_at,
    case when successful_attempt_count > 0 then true else false end as has_successful_payment,
    case
        when successful_attempt_count > 0 and failed_attempt_count > 0 then true
        else false
    end as recovered_after_failure,
    case
        when coalesce(payment_attempt_count, 0) = 0 then 'no_attempt'
        when successful_attempt_count > 0 and failed_attempt_count > 0 then 'recovered_after_failure'
        when successful_attempt_count > 0 then 'succeeded'
        when failed_attempt_count > 0 and unknown_status_attempt_count = 0 then 'failed_only'
        else 'unknown'
    end as payment_outcome,
    case
        when successful_attempt_count = 1 and payment_currency_count = 1
            then abs(successful_payment_amount - cast(total_amount as decimal(18, 2))) <= cast(0.01 as decimal(18, 2))
    end as successful_payment_matches_order_total
from orders_with_city
