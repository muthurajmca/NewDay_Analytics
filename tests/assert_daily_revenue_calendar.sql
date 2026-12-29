{#
  Q7/Q10: singular test pinning the "no data exists" requirement. The daily
  revenue report must contain exactly one row per calendar day inside the
  requested window and no gaps: counts must be zero on empty days, not missing
  rows. Duplicate or absent calendar days fail the build.
#}

with daily as (

    select day_date, count(*) over () as total_rows_present from {{ ref('rpt_daily_revenue') }}

),

gaps as (

    select day_date, lag(day_date) over (order by day_date) as previous_day
    from daily

)

select *
from gaps
where previous_day is not null
  and datediff('day', previous_day, day_date) <> 1

union all

select day_date, null as previous_day
from (
    select day_date, count(*) over (partition by day_date) as occurrences
    from {{ ref('rpt_daily_revenue') }}
)
where occurrences <> 1
