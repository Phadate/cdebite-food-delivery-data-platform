{{ config(alias="stg_postgres__restaurants") }}

with latest_restaurant as (
    select *
    from {{ ref('stg_postgres__restaurants') }}
    qualify row_number() over (
        partition by restaurant_id
        order by updated_at desc nulls last, _bronze_loaded_at desc
    ) = 1
)

select
    restaurant_id,
    initcap(lower(trim(restaurant_name))) as restaurant_name,
    initcap(lower(trim(city))) as city,
    initcap(lower(trim(cuisine_type))) as cuisine_type,
    avg_prep_time_mins,
    is_active,
    created_at,
    updated_at,
    _ingested_at,
    _source_file_path,
    _bronze_loaded_at
from latest_restaurant
