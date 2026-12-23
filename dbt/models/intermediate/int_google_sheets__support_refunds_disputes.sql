{{ config(alias="stg_google_sheets__support_refunds_disputes") }}
{{ latest_by_key(ref('stg_google_sheets__support_refunds_disputes'), ['ticket_id'], ['_ingested_at'], ['ticket_id', 'order_id', 'reason', 'refund_amount', 'status', 'created_at', '_ingested_at', '_source_file_path', '_bronze_loaded_at']) }}
