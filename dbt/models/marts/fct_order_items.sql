{{ config(alias="fct_order_items") }}

select
    order_item_id,
    order_id,
    item_name,
    item_category,
    quantity,
    unit_price,
    line_total,
    created_at,
    is_line_total_valid,
    current_timestamp() as gold_ingestion_timestamp
from {{ ref('int_postgres__order_items') }}
