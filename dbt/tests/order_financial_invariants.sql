select order_id
from {{ ref('fct_orders') }}
where not is_total_valid
   or subtotal_amount < 0
   or delivery_fee < 0
   or discount_amount < 0
   or commission_amount < 0
