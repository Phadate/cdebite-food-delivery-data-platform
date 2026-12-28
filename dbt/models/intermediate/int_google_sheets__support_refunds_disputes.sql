{{ config(alias="stg_google_sheets__support_refunds_disputes") }}

with latest_ticket as (
    select *
    from {{ ref('stg_google_sheets__support_refunds_disputes') }}
    qualify row_number() over (
        partition by ticket_id
        order by _bronze_loaded_at desc
    ) = 1
)

select
    ticket_id,
    order_id,
    lower(trim(reason)) as reason,
    cast(refund_amount as decimal(10, 2)) as refund_amount,
    lower(trim(status)) as status,
    timestamp_seconds(cast(round((cast(created_at as double) - 25569) * 86400) as bigint)) as created_at,
    _ingested_at,
    _source_file_path,
    _bronze_loaded_at
from latest_ticket
