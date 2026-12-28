{{ config(alias="v_refund_reconciliation", materialized="view") }}

select
    r.ticket_id,
    r.order_id,
    r.reason,
    r.refund_amount,
    r.status as refund_status,
    r.created_at,
    to_date(from_utc_timestamp(r.created_at, 'Europe/Lisbon')) as refund_date_lisbon,
    case when o.order_id is null then 'orphan' else 'matched' end as reconciliation_category,
    o.order_id is not null as is_matched,
    o.order_status as matched_order_status,
    p.payment_status as matched_latest_payment_status
from {{ ref('fct_refunds') }} as r
left join {{ ref('fct_orders') }} as o on r.order_id = o.order_id
left join {{ ref('fct_payments') }} as p
    on r.order_id = p.order_id and p.is_latest_attempt
