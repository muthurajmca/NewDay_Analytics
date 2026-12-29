/*
  Product catalog / category attributes (prices, margin, stock, lifecycle).

  This file carries both the authoritative category assignment AND product
  economics, so it is staged as the product-level source of truth. `discontinued`
  arrives as a 'true'/'false' string and is cast to a real boolean here so
  downstream filters are safe and readable.
*/
with source as (

    select * from {{ ref('raw_product_catalog') }}

)

select
    cast(product_id as varchar)       as product_id,
    cast(category_id as varchar)     as category_id,
    trim(cast(category_name as varchar)) as category_name,
    trim(cast(subcategory as varchar))   as subcategory,
    trim(cast(brand as varchar))         as brand,
    cast(supplier_id as varchar)         as supplier_id,
    cast(cost_price as numeric(12,2))    as cost_price,
    cast(retail_price as numeric(12,2)) as retail_price,
    cast(margin_percent as numeric(6,2)) as margin_percent,
    cast(stock_level as integer)         as stock_level,
    cast(reorder_point as integer)       as reorder_point,
    lower(trim(cast(discontinued as varchar))) = 'true' as is_discontinued,
    cast(launch_date as date)            as launch_date,
    cast(last_updated as date)            as last_updated
from source
