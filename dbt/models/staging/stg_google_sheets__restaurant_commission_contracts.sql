{{ config(alias="bronze_google_sheets_restaurant_commission_contracts") }}
{{ landing_parquet('google_sheets', 'restaurant_commission_contracts') | trim }}
