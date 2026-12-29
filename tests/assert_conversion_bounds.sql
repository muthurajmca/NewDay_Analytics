{#
  Q9/Q10: singular test asserting conversion-rate sanity bounds: every
  reported conversion rate must be within [0,1], and attributed purchases can
  never exceed purchases or views (numerators must stay subsets of
  denominators). Catches join fan-out or attribution-window bugs immediately.
#}

with interval_rates as (

    select
        interval_bucket_ts,
        views,
        purchases,
        attributed_purchases,
        conversion_rate
    from {{ ref('rpt_conversion_by_interval') }}

),

overall as (

    select
        total_views as views,
        total_purchases as purchases,
        attributed_purchases,
        conversion_rate
    from {{ ref('rpt_conversion_overall') }}

)

select 'interval' as check_scope, cast(interval_bucket_ts as timestamp) as scope_key,
       views, purchases, attributed_purchases, conversion_rate
from interval_rates
where conversion_rate < 0 or conversion_rate > 1
   or attributed_purchases > purchases
   or attributed_purchases > views

union all

select 'overall', null, views, purchases, attributed_purchases, conversion_rate
from overall
where conversion_rate < 0 or conversion_rate > 1
   or attributed_purchases > purchases
   or attributed_purchases > views
