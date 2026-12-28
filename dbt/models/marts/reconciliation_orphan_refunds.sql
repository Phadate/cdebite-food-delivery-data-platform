{{ config(alias="reconciliation_orphan_refunds") }}

select r.*
from {{ ref('fct_refunds') }} as r
left anti join {{ ref('fct_orders') }} as o on r.order_id = o.order_id
where lower(r.status) = 'approved'
