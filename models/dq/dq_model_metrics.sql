/*
  Q10: model-level metrics (volumes), stored next to the reconciliation rows.

  Advantage of recording row counts per mart per run: size drift is often the
  first visible symptom of an upstream contract break (e.g. a join silently
  becoming fan-out), and having history (via dq_run_audit timestamps) turns a
  hunch into a query. Heredoc-free, union-based construction keeps it portable.
*/
with metrics as (

    select 'stg_sales_orders'      as model_name, count(*) as row_count from {{ ref('stg_sales_orders') }}
    union all
    select 'int_orders_enriched',   count(*) from {{ ref('int_orders_enriched') }}
    union all
    select 'dim_product',           count(*) from {{ ref('dim_product') }}
    union all
    select 'rpt_revenue_by_category_month', count(*) from {{ ref('rpt_revenue_by_category_month') }}
    union all
    select 'rpt_payment_performance',       count(*) from {{ ref('rpt_payment_performance') }}
    union all
    select 'rpt_customer_tiers',            count(*) from {{ ref('rpt_customer_tiers') }}
    union all
    select 'rpt_orders_for_review',         count(*) from {{ ref('rpt_orders_for_review') }}
    union all
    select 'rpt_category_monthly_sales',    count(*) from {{ ref('rpt_category_monthly_sales') }}
    union all
    select 'rpt_category_seasonality',      count(*) from {{ ref('rpt_category_seasonality') }}
    union all
    select 'rpt_daily_revenue',             count(*) from {{ ref('rpt_daily_revenue') }}
    union all
    select 'fct_sales_incremental',          count(*) from {{ ref('fct_sales_incremental') }}
    union all
    select 'stg_events',                     count(*) from {{ ref('stg_events') }}
    union all
    select 'rpt_customer_category_interactions', count(*) from {{ ref('rpt_customer_category_interactions') }}

)

select
    model_name,
    row_count,
    /* A conformed fact should match its source volume exactly; a mart may
       legitimately be smaller. status is therefore informational, with hard
       guarantees enforced by the reconciliation tests instead. */
    case
        when model_name in ('int_orders_enriched', 'fct_sales_incremental')
             and row_count = (select count(*) from {{ ref('stg_sales_orders') }})
            then 'pass'
        when model_name in ('int_orders_enriched', 'fct_sales_incremental')
            then 'fail'
        else 'investigate'
    end as status,
    cast(current_timestamp as timestamp) as checked_at
from metrics
