{#
  Staging layer principle: each raw source gets exactly one staging model that
  performs type casting, trimming/casing and null-normalisation - nothing else.
  Advantage: every downstream model reads the same cleaned, typed contract, so
  null handling is fixed once instead of re-implemented in every question.
#}

/*
  Customers dimension. `status` and `end_date` are normalised so activity can
  be evaluated with plain comparisons downstream (no lower()/date juggling
  repeated per model). Emails are trimmed/lower-cased to make them usable as
  dedup keys later.
*/
with source as (

    select * from {{ ref('raw_customer') }}

),

typed as (

    select
        cast(customer_id as varchar)                          as customer_id,
        trim(cast(customer_name as varchar))                  as customer_name,
        lower(trim(cast(customer_email as varchar)))          as customer_email,
        cast(start_date as date)                              as customer_since_date,
        cast(end_date as date)                                as customer_end_date,
        lower(trim(cast(status as varchar)))                  as status
    from source

)

select
    *,
    /* Explicit end-date semantics: NULL end_date = open-ended membership. */
    case
        when customer_end_date is null then true
        else customer_end_date >= cast(current_date as date)
    end as is_active
from typed
