{#
  Incremental-model helpers.

  Strategy selection is centralized here so model files stay free of
  engine-specific branching:

    * delete+insert on the local DuckDB target — same logical upsert guarantee:
      replays update existing order_id keys instead of duplicating them;
    * merge on a Snowflake target — the native upsert path there. Selection is
      driven by target.type at runtime, so switching warehouses is a profile
      change, not a code change.

  Merge-scan bounding: on Snowflake, get_sales_incremental_predicates() limits
  the MERGE to the lookback window on BOTH sides (temp source and destination)
  so only the recent slice is compared; DuckDB returns no predicates because
  delete+insert already replaces only the re-processed slice. Rows older than
  the lookback are intentionally out of scope for either strategy — that is
  the documented late-arrival contract, with --full-refresh as recovery.
#}

{% macro get_sales_incremental_strategy() -%}
    {%- if target.type == 'snowflake' -%}merge{%- else -%}delete+insert{%- endif -%}
{%- endmacro %}


{#
  Bounded merge predicates for the incremental sales fact (Snowflake only).

  The destination watermark subquery uses the model's own relation, so the
  predicate tracks the table's real max(created_at) at run time. dbt injects
  these expressions into the MERGE with DBT_INTERNAL_SOURCE /
  DBT_INTERNAL_DEST aliases bound to the temp source and the target table.
#}
{% macro get_sales_incremental_predicates() %}
    {%- if target.type == 'snowflake' -%}
        {%- set lb = var('late_arriving_lookback_days', 7) -%}
        {%- set watermark = '(select max(created_at) from ' ~ this ~ ')' -%}
        {{ return([
              'DBT_INTERNAL_SOURCE.created_at >= dateadd(day, -' ~ lb ~ ', ' ~ watermark ~ ')',
              'DBT_INTERNAL_DEST.created_at >= dateadd(day, -' ~ lb ~ ', ' ~ watermark ~ ')'
          ]) }}
    {%- else -%}
        {{ return([]) }}
    {%- endif -%}
{% endmacro %}


{#
  Late-arriving-data filter expression for the incremental sales model.
  Re-processes a sliding lookback window behind the newest event we already
  have. Advantage over "only new rows": backdated orders that arrive inside the
  lookback window are re-merged (upserted) instead of being skipped, while the
  scan stays bounded and cheap. Engine arithmetic is delegated to the
  dispatched subtract_days macro (duckdb interval / snowflake dateadd).
#}
{% macro late_arriving_filter(ts_column, lookback_days=none, cte='max_seen') %}
    {%- set lookback = lookback_days if lookback_days is not none else var('late_arriving_lookback_days', 7) -%}
    {{ ts_column }} >= (
        select {{ subtract_days('max_seen_ts', lookback) }}
        from {{ cte }}
    )
{% endmacro %}
