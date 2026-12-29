{#
  Conformed sales fact - the single join-point every Q1-Q8 mart builds on.

  Why an intermediate layer instead of joining raw sources inside each report:
    * The category resolution rule (catalog wins over the product file) is
      applied exactly once, so every mart agrees on what "product category"
      means. One model, one definition of revenue and category.
    * Inner join to product catalog is intentional: an order whose product
      cannot be resolved has no category and would corrupt category revenue.
      The relationships test on staging makes that population zero; if it ever
      becomes non-zero the build fails loudly here instead of quietly
      under-reporting revenue.
    * Customers are LEFT joined: an order from an unknown customer still has
      valid revenue and category, so revenue metrics stay complete while the
      customer-name columns honestly show NULL (Q3 tiers exclude such rows via
      its own inner join).
#}

with orders as (

    select * from {{ ref('stg_sales_orders') }}

),

catalog as (

    select * from {{ ref('stg_product_catalog') }}

),

customers as (

    select * from {{ ref('stg_customer') }}

),

enriched as (

    select
        orders.order_id,
        orders.product_id,
        orders.customer_id,
        orders.order_date,
        orders.created_at,
        orders.order_amount,
        orders.order_quantity,
        orders.payment_method,
        orders.discount_applied,
        orders.discount_is_unknown,
        orders.effective_discount,
        orders.shipping_cost,
        orders.shipping_cost_is_unknown,
        orders.shipping_ratio,
        orders.revenue_amount,

        catalog.category_id,
        catalog.category_name,
        catalog.retail_price,
        catalog.margin_percent,

        customers.customer_name,
        customers.customer_email
    from orders
    inner join catalog
        on orders.product_id = catalog.product_id
    left join customers
        on orders.customer_id = customers.customer_id

)

select
    *,
    /* Month/quarter keys derived once - keeps every time-grained mart aligned
       to the same date_trunc boundaries (no mixed calendars possible). */
    cast(date_trunc('month', order_date) as date)  as order_month,
    cast(date_trunc('quarter', order_date) as date) as order_quarter
from enriched
