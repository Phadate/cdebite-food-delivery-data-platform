{{ config(alias="dim_users") }}

select
    user_id,
    city,
    signup_at,
    account_status,
    updated_at,
    current_timestamp() as gold_ingestion_timestamp
from {{ ref('int_postgres__users') }}
