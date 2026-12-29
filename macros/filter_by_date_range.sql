{#
  Q7: date-range filter macro.

  Usage inside a model:
      {{ filter_by_date_range(
           'order_date',
           start_var='daily_revenue_start_date',
           end_var='daily_revenue_end_date') }}

  Behaviour chosen deliberately:
    * Bounds are inclusive and come from dbt vars, so callers can reuse the
      macro with any model/column without editing SQL (dynamic development).
    * An empty/missing bound means "unbounded" on that side, and if BOTH sides
      are unbounded the macro emits `1=1` rather than nothing - models keep
      compiling and build as empty-or-full tables. A date range with no data is
      a valid business outcome ("no sales in range"), not a pipeline failure,
      so the model degrades gracefully instead of erroring.
#}
{% macro filter_by_date_range(column, start_var, end_var) -%}
    {%- set start_date = var(start_var, '') -%}
    {%- set end_date = var(end_var, '') -%}
    {%- set clauses = [] -%}
    {%- if start_date -%}
        {%- do clauses.append(column ~ " >= '" ~ start_date ~ "'") -%}
    {%- endif -%}
    {%- if end_date -%}
        {%- do clauses.append(column ~ " <= '" ~ end_date ~ "'") -%}
    {%- endif -%}
    {%- if clauses | length == 0 -%}
        1=1
    {%- else -%}
        {{ clauses | join(' and ') }}
    {%- endif -%}
{%- endmacro %}
