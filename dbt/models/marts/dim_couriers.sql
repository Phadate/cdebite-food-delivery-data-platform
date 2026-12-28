{{ config(alias="dim_couriers") }}

select
    courier_id,
    city,
    vehicle_type,
    created_at,
    current_timestamp() as gold_ingestion_timestamp
from {{ ref('int_postgres__couriers') }}
