{{ config(alias="fct_payments") }}

select
    payment_id,
    order_id,
    payment_method,
    payment_status,
    amount,
    currency,
    provider_txn_ref,
    attempt_number,
    created_at,
    updated_at,
    is_latest_attempt,
    current_timestamp() as gold_ingestion_timestamp
from {{ ref('int_postgres__payments') }}
