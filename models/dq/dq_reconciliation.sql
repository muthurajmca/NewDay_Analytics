{#
  Q10: reconciliation metrics between sources and models.

  Grain: one row per named metric, columns (metric_name, metric_value,
  status, checked_at). Storing metrics as data - rather than only pass/fail
  tests - gives the framework history (join dq_run_audit) and lets analysts
  trend issues like orphan subscriptions over time.

  Metrics covered:
    * three-way revenue parity: sales fact vs monthly category mart vs payment
      mart (must be exactly equal - any drift means a model changed the revenue
      definition);
    * order-count parity including the incremental fact (catches a too-short
      late-arriving lookback window);
    * category-source disagreement: products whose product.csv category pointer
      differs from the catalog (informational - catalog is authoritative);
    * orphan subscriptions: subscription rows whose conformed key is absent from
      the customer dimension (data gap in the source, quantified not hidden);
    * stream duplicate rows removed: raw event rows minus deduplicated rows
      (duplicate detection effectiveness);
    * mart completeness: rows expected vs produced for the tier report.
#}

with fact_rev as (

    select coalesce(sum(revenue_amount), 0) as v,
           count(*) as order_count
    from {{ ref('stg_sales_orders') }}

),

monthly_rev as (

    select coalesce(sum(total_revenue), 0) as v,
           coalesce(sum(total_orders), 0) as order_count
    from {{ ref('rpt_revenue_by_category_month') }}

),

payment_rev as (

    select coalesce(sum(total_revenue), 0) as v,
           coalesce(sum(total_orders), 0) as order_count
    from {{ ref('rpt_payment_performance') }}

),

incremental_counts as (

    select count(*) as order_count
    from {{ ref('fct_sales_incremental') }}

),

category_disagreements as (

    select count(*) as v
    from {{ ref('dim_product') }}
    where category_sources_disagree

),

orphan_subscriptions as (

    select count(*) as v
    from {{ ref('stg_subscription') }} s
    left join {{ ref('stg_customer') }} c
        on s.customer_id = c.customer_id
    where c.customer_id is null

),

stream_duplicates_removed as (

    select
        (select count(*) from {{ ref('raw_events') }})
        - (select count(*) from {{ ref('stg_events') }}) as v

),

tier_completeness as (

    select
        (select count(distinct customer_id)
         from {{ ref('stg_sales_orders') }}
         where customer_id in (select customer_id from {{ ref('stg_customer') }})
        ) as expected_customers,
        (select count(*) from {{ ref('rpt_customer_tiers') }}) as produced_customers

)

select 'revenue_parity_fact_vs_category_monthly' as metric_name,
        abs(fact_rev.v - monthly_rev.v)          as metric_value,
        case when abs(fact_rev.v - monthly_rev.v) < 0.01 then 'pass' else 'fail' end as status,
        cast(current_timestamp as timestamp)      as checked_at
from fact_rev, monthly_rev

union all

select 'revenue_parity_fact_vs_payment',
        abs(fact_rev.v - payment_rev.v),
        case when abs(fact_rev.v - payment_rev.v) < 0.01 then 'pass' else 'fail' end,
        cast(current_timestamp as timestamp)
from fact_rev, payment_rev

union all

select 'order_count_parity_fact_vs_category_monthly',
        abs(fact_rev.order_count - monthly_rev.order_count),
        case when fact_rev.order_count = monthly_rev.order_count then 'pass' else 'fail' end,
        cast(current_timestamp as timestamp)
from fact_rev, monthly_rev

union all

select 'order_count_parity_fact_vs_payment',
        abs(fact_rev.order_count - payment_rev.order_count),
        case when fact_rev.order_count = payment_rev.order_count then 'pass' else 'fail' end,
        cast(current_timestamp as timestamp)
from fact_rev, payment_rev

union all

select 'order_count_parity_fact_vs_incremental',
        abs(fact_rev.order_count - incremental_counts.order_count),
        case when fact_rev.order_count = incremental_counts.order_count then 'pass' else 'fail' end,
        cast(current_timestamp as timestamp)
from fact_rev, incremental_counts

union all

select 'category_sources_disagree_count',
        category_disagreements.v,
        /* Informational: catalog file is authoritative by design decision, so
           disagreement is expected until the source system is fixed. */
        'investigate',
        cast(current_timestamp as timestamp)
from category_disagreements

union all

select 'orphan_subscription_customers',
        orphan_subscriptions.v,
        'investigate',
        cast(current_timestamp as timestamp)
from orphan_subscriptions

union all

select 'stream_duplicate_rows_removed',
        stream_duplicates_removed.v,
        'investigate',
        cast(current_timestamp as timestamp)
from stream_duplicates_removed

union all

select 'customer_tier_row_parity',
        abs(tier_completeness.expected_customers - tier_completeness.produced_customers),
        case when tier_completeness.expected_customers = tier_completeness.produced_customers
             then 'pass' else 'fail' end,
        cast(current_timestamp as timestamp)
from tier_completeness
