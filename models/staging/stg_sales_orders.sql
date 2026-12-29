/*
  Sales fact (order-line grain: one row per order in this sample).

  All Q1-Q8 revenue questions build on this staging contract. Key decisions:

  * nulls in discount_applied / shipping_cost are PRESERVED here (they are
    information - "unknown discount", not "zero discount"). Semantics that need
    a default apply coalesce() explicitly where the default is consumed, so
    each business rule documents its own null policy instead of hiding it.

  * derived measures are centralised once:
      - revenue_amount      : orders with order_quantity = 0 contribute ZERO
                              revenue (Q2 edge case) while remaining countable
                              as orders.
      - effective_discount  : null -> 0 for arithmetic only.
      - shipping_ratio      : guarded against divide-by-zero via nullif, so a
                              zero order_amount yields NULL, not an error.
*/
with source as (

    select * from {{ ref('raw_sales_fact') }}

),

typed as (

    select
        cast(order_id as varchar)                     as order_id,
        cast(product_id as varchar)                   as product_id,
        cast(customer_id as varchar)                  as customer_id,
        cast(order_date as date)                      as order_date,
        cast(created_at as timestamp)                 as created_at,
        cast(order_amount as numeric(12,2))           as order_amount,
        cast(order_quantity as integer)               as order_quantity,
        lower(trim(cast(payment_method as varchar)))  as payment_method,
        cast(discount_applied as numeric(6,4))        as discount_applied,
        cast(shipping_cost as numeric(10,2))         as shipping_cost
    from source

)

select
    *,
    case
        when order_quantity > 0 then order_amount
        else cast(0 as numeric(12,2))
    end as revenue_amount,

    coalesce(discount_applied, 0) as effective_discount,

    cast(
        shipping_cost / nullif(order_amount, 0)
        as numeric(12,6)
    ) as shipping_ratio,

    /* Q5 needs null-visibility, not just coalesced values. */
    discount_applied is null as discount_is_unknown,
    shipping_cost  is null as shipping_cost_is_unknown
from typed
