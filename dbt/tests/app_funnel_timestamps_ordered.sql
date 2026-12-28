with stages as (
    select
        session_id,
        min(case when event_name = 'app_opened' then event_timestamp end) as app_opened_at,
        min(case when event_name = 'restaurant_viewed' then event_timestamp end) as restaurant_viewed_at,
        min(case when event_name = 'item_added' then event_timestamp end) as item_added_at,
        min(case when event_name = 'checkout_started' then event_timestamp end) as checkout_started_at,
        min(case when event_name = 'order_placed' then event_timestamp end) as order_placed_at
    from {{ ref('fct_app_events') }}
    group by session_id
)
select * from stages
where (app_opened_at is not null and restaurant_viewed_at is not null and app_opened_at > restaurant_viewed_at)
   or (restaurant_viewed_at is not null and item_added_at is not null and restaurant_viewed_at > item_added_at)
   or (item_added_at is not null and checkout_started_at is not null and item_added_at > checkout_started_at)
   or (checkout_started_at is not null and order_placed_at is not null and checkout_started_at > order_placed_at)
