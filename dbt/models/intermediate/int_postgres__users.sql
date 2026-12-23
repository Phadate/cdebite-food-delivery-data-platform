{{ config(alias="stg_postgres__users") }}
{{ latest_by_key(ref('stg_postgres__users'), ['user_id'], ['updated_at', '_ingested_at'], ['user_id', 'city', 'signup_at', 'account_status', 'updated_at', '_ingested_at', '_source_file_path', '_bronze_loaded_at']) }}
