with contracts as (
    select contract_id, restaurant_id, effective_from, effective_to
    from {{ ref('dim_commission_contracts') }}
)
select a.contract_id as contract_id_a, b.contract_id as contract_id_b
from contracts as a
join contracts as b
    on a.restaurant_id = b.restaurant_id
    and a.contract_id < b.contract_id
    and a.effective_from <= b.effective_to
    and b.effective_from <= a.effective_to
