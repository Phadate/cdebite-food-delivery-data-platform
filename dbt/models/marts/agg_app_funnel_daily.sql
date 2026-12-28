{{ config(alias="agg_app_funnel_daily") }}

with per_session as (
    select
        session_id,
        min(event_date_lisbon) as stat_date,
        max(case when event_name = 'app_opened' then 1 else 0 end) as reached_app_opened,
        max(case when event_name = 'restaurant_viewed' then 1 else 0 end) as reached_restaurant_viewed,
        max(case when event_name = 'item_added' then 1 else 0 end) as reached_item_added,
        max(case when event_name = 'checkout_started' then 1 else 0 end) as reached_checkout_started,
        max(case when event_name = 'order_placed' then 1 else 0 end) as reached_order_placed
    from {{ ref('fct_app_events') }}
    group by session_id
)
select
    stat_date,
    count(*) as sessions,
    sum(reached_app_opened) as reached_app_opened,
    sum(reached_restaurant_viewed) as reached_restaurant_viewed,
    sum(reached_item_added) as reached_item_added,
    sum(reached_checkout_started) as reached_checkout_started,
    sum(reached_order_placed) as reached_order_placed,
    sum(case when reached_app_opened = 1 and reached_restaurant_viewed = 1
        and reached_item_added = 1 and reached_checkout_started = 1 and reached_order_placed = 1
        then 1 else 0 end) as completed_all_steps,
    sum(case when reached_order_placed = 1 and reached_app_opened = 0 then 1 else 0 end) as sessions_missing_app_opened,
    round(sum(reached_order_placed) / count(*), 4) as order_placement_rate
from per_session
group by stat_date
