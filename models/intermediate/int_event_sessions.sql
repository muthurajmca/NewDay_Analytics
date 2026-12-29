{#
  Event analysis base (Q9).

  Two streaming concerns are solved here, once:

  1) OUT-OF-ORDER SAFETY: every window is ORDERED BY event_ts (event time).
     Window ordering is independent of physical row order, so however the
     stream replayed events, results are identical.

  2) VIEW -> PURCHASE ATTRIBUTION: for each event we carry forward the latest
     'view' timestamp for the same customer+product that occurred BEFORE the
     current event. A purchase converts if it happened within the conversion
     window of that preceding view. The "last preceding view" pattern is robust
     to interleaved add_to_cart events and needs one window pass instead of an
     expensive self-join.

  Also pre-computes the fixed 5-minute interval bucket used by the interval
  conversion report; epoch-flooring inside the macro keeps buckets aligned and
  dialect-free, so the model stays portable if the warehouse changes later.
#}

with events as (

    select * from {{ ref('stg_events') }}

),

catalog as (

    select * from {{ ref('stg_product_catalog') }}

),

with_category as (

    /* Inner join: an event for an unknown product has no category, so it must
       not leak into per-category interaction counts. The staging relationships
     test keeps this population at zero. */
    select
        events.customer_id,
        events.product_id,
        events.interaction_type,
        events.event_ts,
        catalog.category_id,
        catalog.category_name
    from events
    inner join catalog
        on events.product_id = catalog.product_id

),

windowed as (

    select
        *,
        /* Latest preceding view for this customer+product, in event-time order. */
        max(
            case when interaction_type = 'view' then event_ts end
        ) over (
            partition by customer_id, product_id
            order by event_ts
            rows between unbounded preceding and 1 preceding
        ) as last_view_ts
    from with_category

)

select
    *,
    datediff('second', last_view_ts, event_ts) as seconds_since_last_view,

    /* Purchase is "converted" only when a view for the same customer+product
       happened within the conversion window before it. datediff(second,...)
       is native to the warehouse engine. */
    interaction_type = 'purchase'
    and last_view_ts is not null
    and datediff('second', last_view_ts, event_ts)
        between 0 and {{ var('conversion_window_minutes', 5) * 60 }}
    as is_attributed_purchase,

    cast(
        {{ minute_bucket('event_ts', var('conversion_window_minutes', 5)) }}
        as timestamp
    ) as interval_bucket_ts
from windowed
