{{ config(alias="agg_restaurant_performance_monthly") }}

with items_per_order as (
    select order_id, sum(quantity) as items_sold
    from {{ ref('fct_order_items') }}
    group by order_id
)

select
    restaurants.restaurant_id,
    restaurants.restaurant_name,
    date_trunc('month', orders.order_date_lisbon) as month,
    count(*) as orders,
    sum(case when orders.order_status = 'delivered' then orders.gross_merchandise_value end) as delivered_gmv,
    sum(coalesce(items.items_sold, 0)) as items_sold,
    sum(orders.commission_amount) as commission_owed,
    count(distinct orders.order_date) as active_days
from {{ ref('fct_orders') }} as orders
left join {{ ref('dim_restaurants') }} as restaurants
    on orders.restaurant_id = restaurants.restaurant_id
left join items_per_order as items
    on orders.order_id = items.order_id
group by
    restaurants.restaurant_id,
    restaurants.restaurant_name,
    date_trunc('month', orders.order_date_lisbon)
