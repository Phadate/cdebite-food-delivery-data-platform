{{ config(alias="stg_postgres__users") }}

with latest_user as (
    select *
    from {{ ref('stg_postgres__users') }}
    qualify row_number() over (
        partition by user_id
        order by updated_at desc nulls last, _bronze_loaded_at desc
    ) = 1
)

select
    user_id,
    initcap(lower(trim(city))) as city,
    signup_at,
    lower(trim(account_status)) as account_status,
    updated_at,
    _ingested_at,
    _source_file_path,
    _bronze_loaded_at
from latest_user
