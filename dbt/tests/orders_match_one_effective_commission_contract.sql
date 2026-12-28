select orders.order_id
from {{ ref('fct_orders') }} as orders
left join {{ ref('dim_commission_contracts') }} as contracts
    on orders.restaurant_id = contracts.restaurant_id
    and orders.order_date_lisbon between contracts.effective_from and contracts.effective_to
group by orders.order_id
having count(contracts.contract_id) <> 1
