/*
  Product reference file (id, name, category pointer).

  NOTE: this file's `product_category_id` systematically disagrees with
  raw_product_catalog (35 of 35 products). We therefore stage it but treat the
  catalog file as the category source of truth in dim_product; the staging row's
  pointer is retained under a clearly different column name so the disagreement
  is measurable by the dq_reconciliation model instead of silently corrupting
  joins. Advantage of keeping both: the mismatch becomes data, not a mystery.
*/
with source as (

    select * from {{ ref('raw_product') }}

)

select
    cast(product_id as varchar)          as product_id,
    trim(cast(product_name as varchar))  as product_name,
    cast(product_category_id as varchar) as product_file_category_id
from source
