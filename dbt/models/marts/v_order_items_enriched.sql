{{ config(alias="v_order_items_enriched", materialized="view") }}

select
    items.order_item_id,
    items.order_id,
    orders.order_date,
    orders.order_date_lisbon,
    orders.order_status,
    items.item_name,
    items.item_category,
    items.quantity,
    items.unit_price,
    items.line_total,
    items.is_line_total_valid,
    restaurants.restaurant_name,
    restaurants.cuisine_type,
    restaurants.city as restaurant_city
from {{ ref('fct_order_items') }} as items
left join {{ ref('fct_orders') }} as orders
    on items.order_id = orders.order_id
left join {{ ref('dim_restaurants') }} as restaurants
    on orders.restaurant_id = restaurants.restaurant_id
