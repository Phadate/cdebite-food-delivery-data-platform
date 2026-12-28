{{ config(alias="dim_restaurants") }}

select
    restaurant_id,
    restaurant_name,
    cuisine_type,
    city,
    avg_prep_time_mins,
    is_active,
    created_at,
    updated_at,
    current_timestamp() as gold_ingestion_timestamp
from {{ ref('int_postgres__restaurants') }}
