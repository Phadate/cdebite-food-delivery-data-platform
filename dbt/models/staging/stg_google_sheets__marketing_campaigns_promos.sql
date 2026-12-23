{{ config(alias="bronze_google_sheets_marketing_campaigns_promos") }}
{{ landing_parquet('google_sheets', 'marketing_campaigns_promos') | trim }}
