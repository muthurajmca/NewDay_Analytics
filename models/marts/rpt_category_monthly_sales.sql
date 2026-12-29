{#
  Q6 (part 1 of 2): monthly sales trends by product category.

  Grain: (category, month).

  Computes month-over-month growth per category and attaches each month's
  quarter-over-quarter revenue growth (the quarter the month belongs to versus
  the category's previous quarter).

  Why lag() over window instead of a self-join: single scan, and growth for a
  missing previous period surfaces as NULL rather than silently bridging months
  that may not exist - dividing by a neighbouring period that is absent is the
  classic silent-wrong-number bug.
#}

with monthly as (

    select
        category_id,
        category_name,
        order_month,
        sum(revenue_amount) as monthly_revenue,
        count(*)            as monthly_orders
    from {{ ref('int_orders_enriched') }}
    group by category_id, category_name, order_month

),

with_mom as (

    select
        *,
        lag(monthly_revenue) over (
            partition by category_id
            order by order_month
        ) as previous_month_revenue
    from monthly

),

quarterly as (

    select
        category_id,
        cast(date_trunc('quarter', order_month) as date) as quarter_start,
        sum(monthly_revenue) as quarter_revenue
    from monthly
    group by category_id, date_trunc('quarter', order_month)

),

quarter_growth as (

    select
        *,
        lag(quarter_revenue) over (
            partition by category_id
            order by quarter_start
        ) as previous_quarter_revenue
    from quarterly

)

select
    with_mom.category_id,
    with_mom.category_name,
    with_mom.order_month,
    with_mom.monthly_revenue,
    with_mom.monthly_orders,
    with_mom.previous_month_revenue,
    cast(
        with_mom.monthly_revenue
        / nullif(with_mom.previous_month_revenue, 0)
        - 1
        as numeric(12,6)
    ) as mom_growth_pct,
    cast(date_trunc('quarter', with_mom.order_month) as date) as quarter_start,
    cast(
        quarter_growth.quarter_revenue
        / nullif(quarter_growth.previous_quarter_revenue, 0)
        - 1
        as numeric(12,6)
    ) as qoq_growth_pct
from with_mom
inner join quarter_growth
    on with_mom.category_id = quarter_growth.category_id
   and cast(date_trunc('quarter', with_mom.order_month) as date)
      = quarter_growth.quarter_start
