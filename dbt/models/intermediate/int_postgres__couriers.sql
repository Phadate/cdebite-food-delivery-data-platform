{{ config(alias="stg_postgres__couriers") }}

with latest_courier as (
    select *
    from {{ ref('stg_postgres__couriers') }}
    qualify row_number() over (
        partition by courier_id
        order by _bronze_loaded_at desc
    ) = 1
)

select
    courier_id,
    initcap(lower(trim(city))) as city,
    lower(trim(vehicle_type)) as vehicle_type,
    created_at,
    _ingested_at,
    _source_file_path,
    _bronze_loaded_at
from latest_courier
