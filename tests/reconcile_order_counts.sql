{#
  Q10: singular reconciliation test - order counts must agree across the fact,
  both revenue marts, and (critically) the INCREMENTAL fact. If the late-
  arriving lookback window ever becomes too short, this test fails the build:
  the incremental table is missing orders that full-history models contain.
#}

with fact_count as (

    select count(*) as orders, count(distinct order_id) as distinct_orders
    from {{ ref('stg_sales_orders') }}

),

category_monthly_count as (

    select coalesce(sum(total_orders), 0) as orders
    from {{ ref('rpt_revenue_by_category_month') }}

),

payment_count as (

    select coalesce(sum(total_orders), 0) as orders
    from {{ ref('rpt_payment_performance') }}

),

incremental_count as (

    select count(*) as orders, count(distinct order_id) as distinct_orders
    from {{ ref('fct_sales_incremental') }}

),

review_count as (

    select count(*) as orders
    from {{ ref('rpt_orders_for_review') }}

)

select *
from fact_count, category_monthly_count, payment_count, incremental_count, review_count
where fact_count.orders <> fact_count.distinct_orders
   or fact_count.orders <> category_monthly_count.orders
   or fact_count.orders <> payment_count.orders
   or incremental_count.orders <> incremental_count.distinct_orders
   or incremental_count.orders <> fact_count.orders
   or fact_count.orders <> review_count.orders
