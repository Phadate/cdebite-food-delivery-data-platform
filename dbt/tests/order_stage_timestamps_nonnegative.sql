select order_id
from {{ ref('fct_orders') }}
where (preparing_at is not null and preparing_at < placed_at)
   or (picked_up_at is not null and preparing_at is not null and picked_up_at < preparing_at)
   or (delivered_at is not null and picked_up_at is not null and delivered_at < picked_up_at)
