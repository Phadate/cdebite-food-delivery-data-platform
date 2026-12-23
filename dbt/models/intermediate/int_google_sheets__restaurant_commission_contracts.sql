{{ config(alias="stg_google_sheets__restaurant_commission_contracts") }}
{{ latest_by_key(ref('stg_google_sheets__restaurant_commission_contracts'), ['contract_id', 'effective_from'], ['_ingested_at'], ['contract_id', 'restaurant_id', 'restaurant_name', 'commission_pct', 'onboarding_fee', 'effective_from', 'effective_to', '_ingested_at', '_source_file_path', '_bronze_loaded_at']) }}
