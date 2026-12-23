select order_id
from {{ ref('fct_delivery_stage_times') }}
where preparation_minutes < 0
   or restaurant_wait_minutes < 0
   or courier_transit_minutes < 0
   or total_delivery_minutes < 0
