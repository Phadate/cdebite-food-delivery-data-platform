{{ config(alias="bronze_google_sheets_support_refunds_disputes") }}
{{ landing_parquet('google_sheets', 'support_refunds_disputes') | trim }}
