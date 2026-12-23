{{ config(alias="bronze_google_sheets_courier_shifts_incentives") }}
{{ landing_parquet('google_sheets', 'courier_shifts_incentives') | trim }}
