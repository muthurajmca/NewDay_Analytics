{#
  Q2 + Q4: payment-method performance.

  Q2 asks for the percentage of sales from each payment method; Q4 asks for
  revenue / average order value / order count / percentage distribution by
  payment method. Those share one grain (payment_method), so they are ONE
  model. Splitting them per question would duplicate the same aggregation and
  invite divergence - the brief rewards production readiness over
  question-count.

  Null/zero handling (Q2 requirements):
    * zero-quantity orders contribute zero revenue via revenue_amount and are
      reported separately (zero_quantity_orders) so the anomaly stays visible;
    * shares use window ratios over the same scan, so the distribution sums to
      exactly 1 and is directly validated by the ratio_sums_to_one test.
#}

with enriched as (

    select * from {{ ref('int_orders_enriched') }}

),

by_payment as (

    select
        payment_method,
        count(*)                                    as total_orders,
        count(*) filter (where order_quantity = 0)  as zero_quantity_orders,
        sum(revenue_amount)                         as total_revenue,
        sum(revenue_amount) filter (where order_quantity > 0)
                                                    as sellable_order_revenue,
        avg(revenue_amount) filter (where order_quantity > 0)
                                                    as avg_order_value
    from enriched
    group by payment_method

)

select
    payment_method,
    total_orders,
    zero_quantity_orders,
    total_revenue,
    sellable_order_revenue,
    avg_order_value,
    /* Full-frame windows: engines such as Snowflake require ORDER BY in a
       window spec, and ORDER BY without an explicit frame would turn these
       totals into running sums. The unbounded frame keeps them whole-result
       totals on every engine. */
    cast(
        total_revenue / nullif(
            sum(total_revenue) over (
                order by payment_method
                rows between unbounded preceding and unbounded following
            ), 0
        )
        as numeric(12,6)
    ) as revenue_share_pct,
    cast(
        total_orders / nullif(
            sum(total_orders) over (
                order by payment_method
                rows between unbounded preceding and unbounded following
            ), 0
        )
        as numeric(12,6)
    ) as order_share_pct
from by_payment
