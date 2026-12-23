{{ config(alias="stg_postgres__payments") }}
{{ latest_by_key(ref('stg_postgres__payments'), ['payment_id'], ['updated_at', '_ingested_at'], ['payment_id', 'order_id', 'payment_method', 'payment_status', 'amount', 'currency', 'provider_txn_ref', 'attempt_number', 'created_at', 'updated_at', '_ingested_at', '_source_file_path', '_bronze_loaded_at']) }}
