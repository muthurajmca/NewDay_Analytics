/*
  Q9 (part 2 companion): overall funnel summary for the stream window.

  One row: total events after dedup, funnel counts by interaction type, and
  the overall view->purchase conversion rate using the same attribution rule as
  the interval report - identical definitions across grains by construction
  because both read int_event_sessions.
*/
with sessions as (

    select * from {{ ref('int_event_sessions') }}

),

funnel as (

    select
        count(*) as total_events,
        count(*) filter (where interaction_type = 'view')        as total_views,
        count(*) filter (where interaction_type = 'add_to_cart')  as total_add_to_carts,
        count(*) filter (where interaction_type = 'purchase')     as total_purchases,
        count(*) filter (
            where interaction_type = 'purchase'
              and is_attributed_purchase
        ) as attributed_purchases,
        count(distinct customer_id) as distinct_customers,
        min(event_ts) as stream_start_ts,
        max(event_ts) as stream_end_ts
    from sessions

)

select
    *,
    cast(
        attributed_purchases / nullif(total_views, 0)
        as numeric(12,6)
    ) as conversion_rate,
    cast(
        total_purchases / nullif(total_views, 0)
        as numeric(12,6)
    ) as purchase_per_view_rate
from funnel
