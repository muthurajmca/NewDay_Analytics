{#
  Q9/Q10: singular reconciliation test - the event-time RUNNING cumulative
  interactions per (customer, category) must equal the snapshot model's totals.

  This is the assertion that makes out-of-order/duplicate handling trustworthy:
  if dedup double-counted, or windows were ordered by arrival instead of event
  time, final running totals would diverge from the plain aggregate snapshot.
#}

with running_final as (

    select customer_id, category_id, cumulative_interactions as final_running_total
    from (
        select
            customer_id,
            category_id,
            cumulative_interactions,
            row_number() over (
                partition by customer_id, category_id
                order by event_ts desc
            ) as recency_rank
        from {{ ref('rpt_event_cumulative_interactions') }}
    )
    where recency_rank = 1

),

snapshot as (

    select customer_id, category_id, total_interactions
    from {{ ref('rpt_customer_category_interactions') }}

)

select
    coalesce(running_final.customer_id, snapshot.customer_id)      as customer_id,
    coalesce(running_final.category_id, snapshot.category_id)     as category_id,
    running_final.final_running_total,
    snapshot.total_interactions
from running_final
full outer join snapshot
    on running_final.customer_id = snapshot.customer_id
   and running_final.category_id = snapshot.category_id
where coalesce(running_final.final_running_total, -1)
      <> coalesce(snapshot.total_interactions, -1)
