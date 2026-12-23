select
  contract_id,
  effective_from,
  count(*) as row_count
from {{ ref('int_google_sheets__restaurant_commission_contracts') }}
group by contract_id, effective_from
having count(*) > 1
