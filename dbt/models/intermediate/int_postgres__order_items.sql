{{ config(alias="stg_postgres__order_items") }}
{{ latest_by_key(ref('stg_postgres__order_items'), ['order_item_id'], ['created_at', '_ingested_at'], ['order_item_id', 'order_id', 'item_name', 'item_category', 'quantity', 'unit_price', 'line_total', 'created_at', '_ingested_at', '_source_file_path', '_bronze_loaded_at']) }}
