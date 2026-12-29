/*
  Q9 (part 1 companion): final cumulative interaction snapshot per customer and
  product category - the query a stakeholder actually asks ("how many
  interactions has customer X had with category Y?").

  Aggregate-and-pivot over the deduplicated event base keeps this model cheap
  (single scan) and duplicate-safe, because dedup already happened in staging.
*/
with sessions as (

    select * from {{ ref('int_event_sessions') }}

)

select
    customer_id,
    category_id,
    category_name,
    count(*)            as total_interactions,
    count(*) filter (where interaction_type = 'view')        as views,
    count(*) filter (where interaction_type = 'add_to_cart') as add_to_carts,
    count(*) filter (where interaction_type = 'purchase')    as purchases,
    min(event_ts) as first_interaction_ts,
    max(event_ts) as last_interaction_ts
from sessions
group by customer_id, category_id, category_name
