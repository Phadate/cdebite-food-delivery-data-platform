{{ config(alias="stg_postgres__payments", materialized="incremental", incremental_strategy="merge", unique_key="payment_id") }}

with source_rows as (
    select *
    from {{ ref('stg_postgres__payments') }}
    {% if is_incremental() %}
    where _bronze_loaded_at >= (
        select coalesce(max(_bronze_loaded_at), timestamp'1900-01-01 00:00:00')
        from {{ this }}
    )
    {% endif %}
),

latest_payment_record as (
    select *
    from source_rows
    qualify row_number() over (
        partition by payment_id
        order by _bronze_loaded_at desc
    ) = 1
),

ranked_attempts as (
    select
        *,
        row_number() over (
            partition by order_id
            order by attempt_number desc nulls last, created_at desc nulls last, payment_id desc
        ) = 1 as is_latest_attempt
    from latest_payment_record
)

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
    _ingested_at,
    _source_file_path,
    _bronze_loaded_at
from ranked_attempts
