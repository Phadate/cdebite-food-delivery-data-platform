select order_id
from {{ ref('fct_delivery_stage_times') }}
where
    (
        delivered_at is null
        and is_late_over_60_minutes_analytical is not null
    )
    or (
        delivered_at is not null
        and is_late_over_60_minutes_analytical
            <> (unix_timestamp(delivered_at) - unix_timestamp(placed_at) > 60 * 60)
    )
