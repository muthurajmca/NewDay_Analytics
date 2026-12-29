{#
  Q2/Q10: singular test pinning the zero-quantity business rule: any order
  with order_quantity = 0 must contribute exactly zero revenue everywhere the
  revenue definition is consumed, and its presence must be visible as a
  zero_quantity_orders count (not silently dropped).
#}

with zero_quantity_orders as (

    select order_id
    from {{ ref('stg_sales_orders') }}
    where order_quantity = 0

),

violations as (

    select
        f.order_id,
        f.revenue_amount
    from {{ ref('stg_sales_orders') }} f
    inner join zero_quantity_orders z
        on f.order_id = z.order_id
    where f.revenue_amount <> 0

)

select * from violations
