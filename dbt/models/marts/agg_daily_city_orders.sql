{{ config(alias="agg_daily_city_orders") }}

select
    orders.order_date_lisbon as order_date,
    restaurants.city,
    count(*) as total_orders,
    sum(case when orders.order_status = 'delivered' then 1 else 0 end) as delivered_orders,
    sum(case when orders.order_status = 'cancelled' then 1 else 0 end) as cancelled_orders,
    sum(case when orders.order_status = 'delivered' then orders.gross_merchandise_value end) as gross_merchandise_value,
    round(
        avg(case when orders.order_status = 'delivered' then orders.delivery_duration_mins end),
        1
    ) as avg_delivery_duration_mins,
    round(
        sum(case when orders.order_status = 'cancelled' then 1 else 0 end) / count(*),
        4
    ) as cancellation_rate
from {{ ref('fct_orders') }} as orders
inner join {{ ref('dim_restaurants') }} as restaurants
    on orders.restaurant_id = restaurants.restaurant_id
group by orders.order_date_lisbon, restaurants.city
