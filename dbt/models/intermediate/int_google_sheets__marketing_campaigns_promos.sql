{{ config(alias="stg_google_sheets__marketing_campaigns_promos") }}
{{ latest_by_key(ref('stg_google_sheets__marketing_campaigns_promos'), ['campaign_promo_id'], ['_ingested_at'], ['campaign_promo_id', 'campaign_name', 'promo_code', 'discount_type', 'discount_value', 'min_order_subtotal', 'start_date', 'end_date', 'target_city', '_ingested_at', '_source_file_path', '_bronze_loaded_at']) }}
