{#
  Q9 (part 2): view-to-purchase conversion within 5-minute intervals.

  Grain: 5-minute interval bucket (global roll-up).

  Conversion definition: a purchase is "attributed" when the same customer
  viewed the same product within the conversion window immediately before the
  purchase (computed once in int_event_sessions). Reporting conversion as
  attributed_purchases / views keeps the numerator a true subset of the
  denominator, so the rate is always in [0,1] and meaningful even when a
  bucket has purchases but no views (rate becomes NULL, not nonsense).
#}

with sessions as (

    select * from {{ ref('int_event_sessions') }}

),

by_interval as (

    select
        interval_bucket_ts,
        count(*) filter (where interaction_type = 'view')     as views,
        count(*) filter (where interaction_type = 'add_to_cart') as add_to_carts,
        count(*) filter (where interaction_type = 'purchase')    as purchases,
        count(*) filter (
            where interaction_type = 'purchase'
              and is_attributed_purchase
        ) as attributed_purchases
    from sessions
    group by interval_bucket_ts

)

select
    interval_bucket_ts,
    views,
    add_to_carts,
    purchases,
    attributed_purchases,
    cast(
        attributed_purchases / nullif(views, 0)
        as numeric(12,6)
    ) as conversion_rate
from by_interval
