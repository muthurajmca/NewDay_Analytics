/*
  Q1 + Q2: total revenue by product category for each month.

  Grain: (category, month).

  Decisions and why:
    * Single shared input int_orders_enriched means the revenue definition and
      the category mapping are identical across every report - two marts can
      never disagree about "January Electronics revenue".
    * Zero-quantity orders (Q2 edge case, present in the data as ORD006) are
      counted separately and contribute zero revenue via revenue_amount, so
      revenue is not overstated while the anomaly stays visible.
    * The month key is date_trunc-based rather than a formatted string:
      portable across adapters and directly joinable to calendar tables.
    * Share-of-month revenue is computed with a window ratio AFTER aggregation,
      keeping numerator and denominator from the same scan in sync.
*/
with enriched as (

    select * from {{ ref('int_orders_enriched') }}

),

aggregated as (

    select
        category_id,
        category_name,
        order_month,
        sum(revenue_amount) as total_revenue,
        count(*)            as total_orders,
        count(*) filter (where order_quantity = 0) as zero_quantity_orders,
        sum(coalesce(shipping_cost, 0)) as total_shipping_cost,
        sum(revenue_amount * (1 - effective_discount)) as post_discount_revenue
    from enriched
    group by category_id, category_name, order_month

)

select
    category_id,
    category_name,
    order_month,
    total_revenue,
    total_orders,
    zero_quantity_orders,
    total_shipping_cost,
    post_discount_revenue,
    /* Full-frame window: some engines (e.g. Snowflake) require ORDER BY in a
       window specification; with ORDER BY alone the aggregate would become a
       running total, so the explicit unbounded frame preserves the
       whole-partition month total on every engine. */
    cast(
        total_revenue / nullif(
            sum(total_revenue) over (
                partition by order_month
                order by category_id
                rows between unbounded preceding and unbounded following
            ), 0
        )
        as numeric(12,6)
    ) as revenue_share_of_month
from aggregated
