{{ config(alias="fct_payment_attempts") }}

select
    payments.payment_id,
    payments.order_id,
    to_date(orders.placed_at) as order_date,
    to_date(from_utc_timestamp(orders.placed_at, 'Europe/Lisbon')) as order_date_lisbon,
    orders.order_status,
    orders.restaurant_id,
    restaurants.city as restaurant_city,
    payments.payment_method,
    lower(payments.payment_status) as payment_status,
    cast(payments.amount as decimal(18, 2)) as payment_amount,
    payments.currency,
    payments.attempt_number,
    payments.created_at as payment_attempt_at,
    payments.updated_at as payment_updated_at
from {{ ref('int_postgres__payments') }} as payments
left join {{ ref('int_postgres__orders') }} as orders
    on payments.order_id = orders.order_id
left join {{ ref('int_postgres__restaurants') }} as restaurants
    on orders.restaurant_id = restaurants.restaurant_id
