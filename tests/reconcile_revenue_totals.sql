{#
  Q10: singular reconciliation test - revenue totals must agree across the
  fact staging table and BOTH revenue marts (three-way parity, tolerance for
  numeric representation). Returns rows only when parity breaks, so a silent
  change to any mart's revenue definition fails the build.
#}

with fact_total as (

    select coalesce(sum(revenue_amount), 0) as total_revenue
    from {{ ref('stg_sales_orders') }}

),

category_monthly_total as (

    select coalesce(sum(total_revenue), 0) as total_revenue
    from {{ ref('rpt_revenue_by_category_month') }}

),

payment_total as (

    select coalesce(sum(total_revenue), 0) as total_revenue
    from {{ ref('rpt_payment_performance') }}

),

tier_total as (

    select coalesce(sum(total_purchase_amount), 0) as total_revenue
    from {{ ref('rpt_customer_tiers') }}

)

select *
from fact_total, category_monthly_total, payment_total, tier_total
where abs(fact_total.total_revenue - category_monthly_total.total_revenue) > 0.01
   or abs(fact_total.total_revenue - payment_total.total_revenue) > 0.01
   or abs(fact_total.total_revenue - tier_total.total_revenue) > 0.01
