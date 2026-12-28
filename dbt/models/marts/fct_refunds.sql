{{ config(alias="fct_refunds") }}

select
    ticket_id,
    order_id,
    reason,
    refund_amount,
    status,
    created_at,
    current_timestamp() as gold_ingestion_timestamp
from {{ ref('int_google_sheets__support_refunds_disputes') }}
