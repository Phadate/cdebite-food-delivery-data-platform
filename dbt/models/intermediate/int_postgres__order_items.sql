{{ config(alias="stg_postgres__order_items", materialized="incremental", incremental_strategy="merge", unique_key="order_item_id") }}

with source_rows as (
    select *
    from {{ ref('stg_postgres__order_items') }}
    {% if is_incremental() %}
    where _bronze_loaded_at >= (
        select coalesce(max(_bronze_loaded_at), timestamp'1900-01-01 00:00:00')
        from {{ this }}
    )
    {% endif %}
),

latest_item as (
    select *
    from source_rows
    qualify row_number() over (
        partition by order_item_id
        order by _bronze_loaded_at desc
    ) = 1
)

select
    order_item_id,
    order_id,
    item_name,
    item_category,
    cast(quantity as bigint) as quantity,
    unit_price,
    line_total,
    created_at,
    case when quantity * unit_price = line_total then true else false end as is_line_total_valid,
    _ingested_at,
    _source_file_path,
    _bronze_loaded_at
from latest_item
