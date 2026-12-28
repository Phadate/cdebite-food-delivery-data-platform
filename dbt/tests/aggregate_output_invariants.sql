select 'agg_daily_city_orders' as model_name
where exists (
    select 1 from {{ ref('agg_daily_city_orders') }}
    where total_orders < 0 or delivered_orders < 0 or cancelled_orders < 0
       or delivered_orders + cancelled_orders > total_orders
       or cancellation_rate < 0 or cancellation_rate > 1
)
union all
select 'agg_courier_performance_daily' as model_name
where exists (
    select 1 from {{ ref('agg_courier_performance_daily') }}
    where deliveries < 0 or shift_hours < 0 or deliveries_per_hour < 0
)
union all
select 'agg_restaurant_performance_monthly' as model_name
where exists (
    select 1 from {{ ref('agg_restaurant_performance_monthly') }}
    where orders < 0 or delivered_gmv < 0 or items_sold < 0 or commission_owed < 0
)
union all
select 'agg_promo_effectiveness' as model_name
where exists (
    select 1 from {{ ref('agg_promo_effectiveness') }}
    where redemptions < 0 or discount_given < 0 or promo_gmv < 0
)
