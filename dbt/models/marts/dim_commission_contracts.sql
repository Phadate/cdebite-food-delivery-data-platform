{{ config(alias="dim_commission_contracts") }}

select
    contract_id,
    restaurant_id,
    commission_pct,
    onboarding_fee,
    effective_from,
    effective_to,
    current_timestamp() as gold_ingestion_timestamp
from {{ ref('int_google_sheets__restaurant_commission_contracts') }}
