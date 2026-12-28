{{ config(alias="dim_date") }}

with operational_dates as (
    select order_date as date from {{ ref('int_postgres__orders') }}
    union all
    select event_date as date from {{ ref('int_s3__app_events') }}
    union all
    select ping_date as date from {{ ref('int_s3__driver_gps_pings') }}
    union all
    select to_date(shift_start_ts) as date from {{ ref('int_google_sheets__courier_shifts_incentives') }}
    union all
    select to_date(created_at) as date from {{ ref('int_google_sheets__support_refunds_disputes') }}
),

campaign_bounds as (
    select min(start_date) as campaign_start_date, max(end_date) as campaign_end_date
    from {{ ref('int_google_sheets__marketing_campaigns_promos') }}
),

date_bounds as (
    select
        min(operational.date) as first_date,
        greatest(max(operational.date), campaign.campaign_end_date) as last_date
    from operational_dates as operational
    cross join campaign_bounds as campaign
    group by campaign.campaign_end_date
),

date_spine as (
    select explode(sequence(first_date, last_date, interval 1 day)) as date
    from date_bounds
    where first_date is not null and last_date is not null
)

select
    date,
    year(date) as year,
    month(date) as month,
    dayofmonth(date) as day,
    date_format(date, 'MMMM') as month_name,
    dayofweek(date) as day_of_week,
    date_format(date, 'EEEE') as day_name,
    dayofweek(date) in (1, 7) as is_weekend,
    current_timestamp() as gold_ingestion_timestamp
from date_spine
