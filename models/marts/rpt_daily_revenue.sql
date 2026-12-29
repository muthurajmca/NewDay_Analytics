{#
  Q7: daily revenue totals, driven by the reusable date-range macro.

  How the macro is used: {{ filter_by_date_range(...) }} emits the WHERE clause
  from dbt vars, so the same model serves "full history", "last month", or any
  ad-hoc slice at run time:
      dbt run --select rpt_daily_revenue \
        --vars '{daily_revenue_start_date: 2024-03-01, daily_revenue_end_date: 2024-03-31}'

  "No data exists for the range" is handled structurally, not with an error:
    * a calendar spine generated from the requested bounds guarantees zero
      rows still materialise as explicit zero-revenue days (gaps become data);
    * aggregates LEFT JOIN the spine, so revenue rows can never be lost and
      report columns fall back to typed zeros instead of NULLs;
    * bounds are derived from the FILTERED data, so the spine covers exactly
      the requested window (empty window -> empty-but-valid table).
  Weather is LEFT joined as optional enrichment and can never affect revenue
  figures - composability without coupling.
#}

with filtered as (

    select *
    from {{ ref('int_orders_enriched') }}
    where {{ filter_by_date_range(
                'order_date',
                start_var='daily_revenue_start_date',
                end_var='daily_revenue_end_date') }}

),

bounds as (

    /* Bounds prefer the REQUESTED window when vars are provided: the spine
       then covers the full requested range, so genuinely empty days surface as
       zero-revenue rows - the Q7 "no data exists" requirement. Without vars we
       fall back to the filtered data's own extent. NULL bounds (empty window)
       still yield an empty-but-valid table. */
    select
        {% if var('daily_revenue_start_date', '') != '' %}
            cast('{{ var("daily_revenue_start_date") }}' as date)
        {% else %}
            (select min(order_date) from filtered)
        {% endif %} as range_start,
        {% if var('daily_revenue_end_date', '') != '' %}
            cast('{{ var("daily_revenue_end_date") }}' as date)
        {% else %}
            (select max(order_date) from filtered)
        {% endif %} as range_end

),

days as (

    {{ day_spine('bounds', 'bounds.range_start', 'bounds.range_end') }}

),

daily as (

    select
        cast(order_date as date) as day_date,
        sum(revenue_amount)      as daily_revenue,
        count(*)                 as daily_orders,
        count(distinct customer_id) as daily_customers
    from filtered
    group by cast(order_date as date)

),

weather as (

    select
        weather_date,
        avg(temperature)   as avg_temperature,
        avg(precipitation) as avg_precipitation
    from {{ ref('stg_weather') }}
    group by weather_date

)

select
    days.day_date,
    coalesce(daily.daily_revenue, 0)   as daily_revenue,
    coalesce(daily.daily_orders, 0)    as daily_orders,
    coalesce(daily.daily_customers, 0) as daily_customers,
    weather.avg_temperature,
    weather.avg_precipitation
from days
left join daily
    on days.day_date = daily.day_date
left join weather
    on days.day_date = weather.weather_date
