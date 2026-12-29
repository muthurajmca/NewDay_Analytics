{#
  Cross-adapter helpers.

  Why: date arithmetic and time bucketing are the two areas where SQL engines
  genuinely differ. Isolating them behind adapter.dispatch() macros keeps the
  model SQL dialect-free. DuckDB implementations live here; when a second
  warehouse target is connected later, adapter-specific variants (e.g.
  `<adapter>__subtract_days`) can be added beside them without touching models.
#}

{% macro subtract_days(expr, days) %}
    {{ adapter.dispatch('subtract_days')(expr, days) }}
{% endmacro %}

{# DuckDB: native INTERVAL arithmetic. #}
{% macro duckdb__subtract_days(expr, days) %}
    ({{ expr }} - interval {{ days }} day)
{% endmacro %}

{#
  Engine variants for a Snowflake target. They sit beside the DuckDB ones and
  activate automatically when profiles.yml gains a snowflake target (plus the
  dbt-snowflake adapter install) — models never branch on engine.
#}
{% macro snowflake__subtract_days(expr, days) %}
    dateadd(day, -{{ days }}, {{ expr }})
{% endmacro %}


{#
  Event-stream timestamp column reference.

  The kafka seed's column is literally named `timestamp` - a type keyword on
  some engines. Resolving the reference per adapter avoids a portability trap:
  DuckDB matches the lowercased quoted form `"timestamp"`, while Snowflake
  stores the seed column unquoted as TIMESTAMP and folds a quoted
  `"timestamp"` to lowercase, yielding invalid-identifier errors. The Snowflake
  variant therefore references the column unquoted (case-insensitive fold).
#}
{% macro event_ts_column() %}
    {{ adapter.dispatch('event_ts_column')() }}
{% endmacro %}

{% macro duckdb__event_ts_column() %}"timestamp"{% endmacro %}

{% macro snowflake__event_ts_column() %}TIMESTAMP{% endmacro %}


{#
  Bucket a timestamp into fixed N-minute intervals (used by the conversion
  analysis). Rounding epoch seconds keeps buckets aligned to wall-clock
  boundaries without relying on engine-specific time_bucket functions.
#}
{% macro minute_bucket(expr, minutes) %}
    {{ adapter.dispatch('minute_bucket')(expr, minutes) }}
{% endmacro %}

{% macro duckdb__minute_bucket(expr, minutes) %}
    to_timestamp(floor(epoch({{ expr }}) / ({{ minutes }} * 60)) * ({{ minutes }} * 60))
{% endmacro %}

{% macro snowflake__minute_bucket(expr, minutes) %}
    dateadd(
        second,
        floor(date_part(epoch_seconds, {{ expr }}) / ({{ minutes }} * 60)) * ({{ minutes }} * 60),
        '1970-01-01'::timestamp_tz
    )
{% endmacro %}


{#
  Day-level calendar spine between two bound columns of a `bounds` CTE.
  Used by the daily revenue model so days with zero sales still show up as
  zero-revenue rows ("handle cases where no data exists") instead of the day
  silently disappearing from the report.
#}
{% macro day_spine(bounds_cte, start_col, end_col) %}
    {{ adapter.dispatch('day_spine')(bounds_cte, start_col, end_col) }}
{% endmacro %}

{% macro duckdb__day_spine(bounds_cte, start_col, end_col) %}
    select unnest(generate_series({{ start_col }}, {{ end_col }}, interval 1 day)) as day_date
    from {{ bounds_cte }}
{% endmacro %}

{#
  Snowflake has no generate_series; its table generator needs a literal row
  count, so we over-generate and filter to the bounds — same output shape as
  the DuckDB variant.
#}
{% macro snowflake__day_spine(bounds_cte, start_col, end_col) %}
    select dateadd(day, seq, {{ start_col }}) as day_date
    from {{ bounds_cte }},
         lateral (
             select row_number() over (order by seq4()) - 1 as seq
             from table(generator(rowcount => 100000))
         ) g
    where dateadd(day, seq, {{ start_col }}) <= {{ end_col }}
{% endmacro %}
