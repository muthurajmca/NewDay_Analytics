{#
  Q8: incremental sales fact.

  Grain: order (unique_key = order_id), so replays are idempotent upserts
  rather than duplicates.

  Strategy selection is centralised in macros/incremental_utils.sql:
    * delete+insert on the local DuckDB target: replays update existing
      order_id keys instead of duplicating them, keeping the framework
      testable without warehouse credentials;
    * merge on a Snowflake target, selected automatically from target.type,
      with the merge scan bounded to the lookback window on both sides via the
      same macro file's predicate helper — model SQL stays engine-neutral.

  Performance choices:
    * only the NEW/recent slice is scanned from the source on incremental runs
      (WHERE created_at >= max(created_at) - lookback), so runtime scales with
      the change set, not history size;
    * on_schema_change = 'sync_all_columns' keeps schema evolution automatic.

  Late-arriving data:
    * the sliding lookback window re-reads rows whose created_at falls inside
      the window even if a later watermark already exists, so backdated orders
      are re-merged (updated) instead of being skipped by a naive "new only"
      predicate. Lookback length is a var - widen it if SLAs allow later
      arrivals. Full-refresh always rebuilds the complete history, so recovery
      from any watermark drift is one --full-refresh flag away.

  Data quality:
    * the model reads the same conformed input as every other mart, so all
      generic tests apply unchanged;
    * the order-count reconciliation test compares this table against staging
      after every incremental run - it is the alarm that the lookback window
      is too short.
#}

{{ config(
    materialized='incremental',
    unique_key='order_id',
    incremental_strategy=get_sales_incremental_strategy(),
    incremental_predicates=get_sales_incremental_predicates(),
    on_schema_change='sync_all_columns'
) }}

{#
  Scaling note: on Snowflake the merge scan is bounded to the lookback window
  on both sides via the centralized predicate macro in
  macros/incremental_utils.sql (get_sales_incremental_predicates); on DuckDB
  delete+insert already replaces only the re-processed slice, so no predicates
  are emitted. Keeping this in macros (not the model body) means the tuning
  lives where the strategy does, and stays reviewable in one file.
#}

with source as (

    select * from {{ ref('int_orders_enriched') }}

),

max_seen as (

    {% if is_incremental() %}
    select max(created_at) as max_seen_ts
    from {{ this }}
    {% else %}
    /* First run: no watermark exists; the filter must be a harmless tautology
       so the same SQL text serves full build and incremental paths. */
    select cast(null as timestamp) as max_seen_ts
    {% endif %}

)

select
    order_id,
    product_id,
    customer_id,
    order_date,
    created_at,
    order_amount,
    order_quantity,
    payment_method,
    discount_applied,
    effective_discount,
    shipping_cost,
    shipping_ratio,
    revenue_amount,
    category_id,
    category_name,
    customer_name,
    order_month,
    order_quarter,
    cast(current_timestamp as timestamp) as dbt_updated_at
from source
{% if is_incremental() %}
where {{ late_arriving_filter('source.created_at', cte='max_seen') }}
{% endif %}
