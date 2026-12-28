{{ config(alias="stg_google_sheets__restaurant_commission_contracts") }}

with latest_contract_version as (
    select *
    from {{ ref('stg_google_sheets__restaurant_commission_contracts') }}
    qualify row_number() over (
        partition by contract_id, effective_from
        order by _bronze_loaded_at desc
    ) = 1
)

select
    contract_id,
    restaurant_id,
    restaurant_name,
    cast(commission_pct as decimal(5, 2)) as commission_pct,
    cast(onboarding_fee as decimal(10, 2)) as onboarding_fee,
    date_add(date'1899-12-30', cast(effective_from as int)) as effective_from,
    date_add(date'1899-12-30', cast(effective_to as int)) as effective_to,
    _ingested_at,
    _source_file_path,
    _bronze_loaded_at
from latest_contract_version
