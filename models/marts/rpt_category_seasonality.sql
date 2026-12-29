{#
  Q6 (part 2 of 2): category seasonality summary.

  Grain: category (one row per category).

  Answers the remaining Q6 requirements on top of the monthly trend model:
    * best/worst performing month per category via row_number ordering on
      monthly revenue - ties resolved deterministically by earliest month;
    * quarter-over-quarter growth summarised for the LATEST quarter versus the
      previous quarter (the headline number a category manager wants);
    * coefficient of variation = stddev_samp / avg_monthly_revenue to measure
      sales volatility. Sample stddev (not population) because months are a
      sample of the category's sales process; CV is null when fewer than two
      months exist or average is zero, which is the honest answer.
#}

with monthly as (

    select
        category_id,
        category_name,
        order_month,
        total_revenue as monthly_revenue
    from {{ ref('rpt_revenue_by_category_month') }}

),

quarterly as (

    select
        category_id,
        cast(date_trunc('quarter', order_month) as date) as quarter_start,
        sum(monthly_revenue) as quarter_revenue
    from monthly
    group by category_id, date_trunc('quarter', order_month)

),

latest_quarters as (

    select
        *,
        lag(quarter_revenue) over (
            partition by category_id
            order by quarter_start
        ) as previous_quarter_revenue,
        row_number() over (
            partition by category_id
            order by quarter_start desc
        ) as recency_rank
    from quarterly

),

monthly_ranks as (

    select
        *,
        row_number() over (
            partition by category_id
            order by monthly_revenue desc, order_month
        ) as best_month_rank,
        row_number() over (
            partition by category_id
            order by monthly_revenue asc, order_month
        ) as worst_month_rank
    from monthly

),

stats as (

    select
        category_id,
        avg(monthly_revenue)   as avg_monthly_revenue,
        stddev_samp(monthly_revenue) as stddev_monthly_revenue,
        count(*)               as observed_months
    from monthly
    group by category_id

)

select
    stats.category_id,
    stats.avg_monthly_revenue,
    stats.stddev_monthly_revenue,
    stats.observed_months,
    cast(
        stats.stddev_monthly_revenue / nullif(stats.avg_monthly_revenue, 0)
        as numeric(12,6)
    ) as coefficient_of_variation,

    best.category_name,
    best.order_month as best_month,
    best.monthly_revenue as best_month_revenue,
    worst.order_month as worst_month,
    worst.monthly_revenue as worst_month_revenue,

    latest.quarter_start as latest_quarter,
    latest.quarter_revenue as latest_quarter_revenue,
    latest.previous_quarter_revenue,
    cast(
        latest.quarter_revenue
        / nullif(latest.previous_quarter_revenue, 0)
        - 1
        as numeric(12,6)
    ) as qoq_growth_pct
from stats
inner join monthly_ranks best
    on stats.category_id = best.category_id
   and best.best_month_rank = 1
inner join monthly_ranks worst
    on stats.category_id = worst.category_id
   and worst.worst_month_rank = 1
inner join latest_quarters latest
    on stats.category_id = latest.category_id
   and latest.recency_rank = 1
