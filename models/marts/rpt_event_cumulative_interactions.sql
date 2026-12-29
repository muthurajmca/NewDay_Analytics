{#
  Q9 (part 1): cumulative interactions per customer grouped by product category.

  Two grains, two models - this one is the event-time RUNNING total (customer,
  category, event) and its companion rpt_customer_category_interactions is the
  final per-(customer, category) snapshot. Keeping both lets a reviewer see the
  trend AND the headline number, and lets a reconciliation test assert that the
  running total's last value equals the snapshot (see
  tests/reconcile_event_cumulative.sql).

  Out-of-order handling: cumulative counts are computed with SUM() OVER ordered
  BY event_ts. Window order is event time, never file order, so replaying the
  stream in any order yields identical cumulative values.
#}

with sessions as (

    select * from {{ ref('int_event_sessions') }}

),

with_running as (

    select
        customer_id,
        category_id,
        category_name,
        event_ts,
        interaction_type,
        sum(1) over (
            partition by customer_id, category_id
            order by event_ts
            rows between unbounded preceding and current row
        ) as cumulative_interactions,
        sum(case when interaction_type = 'view' then 1 else 0 end) over (
            partition by customer_id, category_id
            order by event_ts
            rows between unbounded preceding and current row
        ) as cumulative_views,
        sum(case when interaction_type = 'add_to_cart' then 1 else 0 end) over (
            partition by customer_id, category_id
            order by event_ts
            rows between unbounded preceding and current row
        ) as cumulative_add_to_carts,
        sum(case when interaction_type = 'purchase' then 1 else 0 end) over (
            partition by customer_id, category_id
            order by event_ts
            rows between unbounded preceding and current row
        ) as cumulative_purchases
    from sessions

)

select * from with_running
