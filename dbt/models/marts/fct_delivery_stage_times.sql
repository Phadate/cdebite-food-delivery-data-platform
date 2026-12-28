{{ config(alias="fct_delivery_stage_times") }}

with order_context as (
    select
        orders.order_id,
        to_date(orders.placed_at) as order_date,
        to_date(from_utc_timestamp(orders.placed_at, 'Europe/Lisbon')) as order_date_lisbon,
        hour(orders.placed_at) as order_hour_utc,
        orders.placed_at,
        orders.preparing_at,
        orders.picked_up_at,
        orders.delivered_at,
        orders.cancelled_at,
        orders.order_status,
        orders.restaurant_id,
        restaurants.city as restaurant_city,
        restaurants.cuisine_type,
        orders.courier_id,
        couriers.city as courier_city,
        couriers.vehicle_type
    from {{ ref('int_postgres__orders') }} as orders
    left join {{ ref('int_postgres__restaurants') }} as restaurants
        on orders.restaurant_id = restaurants.restaurant_id
    left join {{ ref('int_postgres__couriers') }} as couriers
        on orders.courier_id = couriers.courier_id
)

select
    order_id,
    order_date,
    order_date_lisbon,
    order_hour_utc,
    order_status,
    restaurant_id,
    restaurant_city,
    cuisine_type,
    courier_id,
    courier_city,
    vehicle_type,
    placed_at,
    preparing_at,
    picked_up_at,
    delivered_at,
    cancelled_at,
    case
        when preparing_at is not null
            then round((unix_timestamp(preparing_at) - unix_timestamp(placed_at)) / 60.0, 2)
    end as preparation_minutes,
    case
        when preparing_at is not null and picked_up_at is not null
            then round((unix_timestamp(picked_up_at) - unix_timestamp(preparing_at)) / 60.0, 2)
    end as restaurant_wait_minutes,
    case
        when picked_up_at is not null and delivered_at is not null
            then round((unix_timestamp(delivered_at) - unix_timestamp(picked_up_at)) / 60.0, 2)
    end as courier_transit_minutes,
    case
        when placed_at is not null and delivered_at is not null
            then round((unix_timestamp(delivered_at) - unix_timestamp(placed_at)) / 60.0, 2)
    end as total_delivery_minutes,
    case
        when delivered_at is null then cast(null as boolean)
        else unix_timestamp(delivered_at) - unix_timestamp(placed_at) > 60 * 60
    end as is_late_over_60_minutes_analytical,
    case when delivered_at is not null then true else false end as is_delivered,
    case when courier_id is not null then true else false end as has_assigned_courier
from order_context
