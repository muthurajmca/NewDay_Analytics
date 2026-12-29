{#
  Q3: customer value tiering.

  Grain: customer.

  Rules implemented:
    * total purchase amount = sum of revenue_amount (zero-quantity orders add
      nothing), the same revenue definition used by every other model;
    * tiers: >= high threshold "High Value", >= medium threshold "Medium Value",
      otherwise "Low Value". Thresholds come from vars so re-tiering is a re-run
      with new parameters, not a code change;
    * customer names are included from the dimension; subscription plan is LEFT
      joined purely as enrichment - it must never drop or inflate purchase
      metrics, because some subscriptions belong to customers outside the
      customer dimension (quantified in dq_reconciliation).
#}

with enriched as (

    select * from {{ ref('int_orders_enriched') }}

),

subscriptions as (

    select
        customer_id,
        max(plan_type) as plan_type
    from {{ ref('stg_subscription') }}
    group by customer_id

),

customer_totals as (

    select
        customer_id,
        max(customer_name)       as customer_name,
        max(customer_email)      as customer_email,
        sum(revenue_amount)      as total_purchase_amount,
        count(distinct order_id) as order_count
    from enriched
    /* Orders whose customer cannot be resolved to the dimension have no
       nameable tier owner; excluding them keeps the tier report truthful. The
       staging relationships test keeps this population at zero anyway. */
    where customer_name is not null
    group by customer_id

)

select
    customer_totals.customer_id,
    customer_totals.customer_name,
    customer_totals.customer_email,
    subscriptions.plan_type,
    customer_totals.total_purchase_amount,
    customer_totals.order_count,

    case
        when customer_totals.total_purchase_amount >= {{ var('tier_high_value_threshold', 1000) }}
            then 'High Value'
        when customer_totals.total_purchase_amount >= {{ var('tier_medium_value_threshold', 500) }}
            then 'Medium Value'
        else 'Low Value'
    end as customer_tier
from customer_totals
left join subscriptions
    on customer_totals.customer_id = subscriptions.customer_id
