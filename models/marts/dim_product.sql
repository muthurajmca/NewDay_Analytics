/*
  Product dimension (marts layer).

  Category resolution decision: the catalog file's category_id/category_name
  wins; the product file's pointer is retained as product_file_category_id for
  auditability. Advantage: revenue-by-category reports use one authoritative
  assignment, and the disagreement remains inspectable instead of being quietly
  resolved two different ways in two models.
*/
with catalog as (

    select * from {{ ref('stg_product_catalog') }}

),

product_file as (

    select * from {{ ref('stg_product') }}

)

select
    catalog.product_id,
    coalesce(product_file.product_name, 'unknown product ' || catalog.product_id) as product_name,
    catalog.category_id,
    catalog.category_name,
    catalog.subcategory,
    catalog.brand,
    catalog.supplier_id,
    catalog.cost_price,
    catalog.retail_price,
    catalog.margin_percent,
    catalog.stock_level,
    catalog.reorder_point,
    catalog.is_discontinued,
    catalog.launch_date,
    catalog.last_updated,
    product_file.product_file_category_id,
    /* Surfaced disagreement flag: consumed by dq_reconciliation to count
       products whose two source files disagree on category. */
    product_file.product_file_category_id is not null
    and product_file.product_file_category_id <> catalog.category_id
    as category_sources_disagree
from catalog
left join product_file
    on catalog.product_id = product_file.product_id
