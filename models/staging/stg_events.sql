/*
  Simulated Kafka event stream (Q9).

  Streaming-style data cannot be trusted for ordering or uniqueness, so staging
  applies the two guarantees the questions demand, in one place:

  1) DUPLICATE DETECTION: exact-duplicate rows are collapsed with
     row_number() over the full natural key INCLUDING the event timestamp.
     QUALIFY is supported by the local warehouse engine, keeping the model
     dialect-free.

  2) OUT-OF-ORDER EVENTS: staging deliberately does NOT re-order rows.
     Correctness comes from downstream window functions partitioned and ordered
     BY EVENT TIME, never by arrival order - the same contract a real streaming
     job would need. Anything computed positionally would be the bug.

  The `timestamp` seed column is read via the dispatched event_ts_column()
  macro and renamed to event_ts: DuckDB matches the quoted lowercase form
  `"timestamp"`, whereas Snowflake stores the seed column unquoted as TIMESTAMP
  and folds a quoted `"timestamp"` to lowercase, raising invalid-identifier
  errors. The macro keeps that quoting difference out of model SQL.
*/
with source as (

    select * from {{ ref('raw_events') }}

),

typed as (

    select
        cast(customer_id as varchar)                    as customer_id,
        cast(product_id as varchar)                     as product_id,
        lower(trim(cast(interaction_type as varchar))) as interaction_type,
        cast({{ event_ts_column() }} as timestamp)            as event_ts
    from source

),

deduplicated as (

    select *,
        /* ORDER BY event_ts is required by engines like Snowflake, which
           demand an ordered window specification even for ranking-only use;
           DuckDB accepts either form. The partition already contains event_ts,
           so the ordering changes nothing about which single row survives. */
        row_number() over (
            partition by customer_id, product_id, interaction_type, event_ts
            order by event_ts
        ) as duplicate_rank
    from typed

)

select
    customer_id,
    product_id,
    interaction_type,
    event_ts
from deduplicated
where duplicate_rank = 1
