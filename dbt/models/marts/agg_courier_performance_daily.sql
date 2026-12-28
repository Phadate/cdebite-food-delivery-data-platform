{{ config(alias="agg_courier_performance_daily") }}

with delivered_orders as (
    select courier_id, to_date(from_utc_timestamp(delivered_at, 'Europe/Lisbon')) as stat_date, count(*) as deliveries
    from {{ ref('fct_orders') }}
    where order_status = 'delivered'
    group by courier_id, to_date(from_utc_timestamp(delivered_at, 'Europe/Lisbon'))
),

shift_hours as (
    select courier_id, shift_date_lisbon as stat_date, sum(shift_duration_hours) as shift_hours
    from {{ ref('fct_courier_shifts') }}
    group by courier_id, shift_date_lisbon
)

select
    orders.courier_id,
    orders.stat_date,
    orders.deliveries,
    shifts.shift_hours,
    round(orders.deliveries / nullif(shifts.shift_hours, 0), 2) as deliveries_per_hour
from delivered_orders as orders
left join shift_hours as shifts
    on orders.courier_id = shifts.courier_id
    and orders.stat_date = shifts.stat_date
