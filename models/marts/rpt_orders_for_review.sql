{#
  Q5: order review flags.

  Grain: order (full population retained, flag columns added).

  Business rules:
    * flag_discount_over_threshold when discount_applied > 30%
    * flag_shipping_over_threshold when shipping_cost > 10% of order_amount

  Null policy (explicit, per the question):
    * discount_applied NULL  -> treated as 0 discount (safe default: do not
      accuse an order of over-discounting on unknown data), AND recorded via
      discount_is_unknown so the review queue can prioritise fixing the source.
    * shipping_cost NULL     -> treated as 0 cost, likewise recorded.
    * shipping ratio uses nullif(order_amount,0) so a zero-amount order yields
      NULL ratio and can never raise a divide-by-zero error.

  Keeping flagged AND unflagged rows in one table means the same model serves
  review-queue filtering (`where requires_review`) and denominator metrics
  (what share of orders get flagged) without a second model.
#}

with enriched as (

    select * from {{ ref('int_orders_enriched') }}

),

flagged as (

    select
        order_id,
        customer_id,
        customer_name,
        product_id,
        category_name,
        order_date,
        order_amount,
        order_quantity,
        discount_applied,
        discount_is_unknown,
        coalesce(discount_applied, 0) as effective_discount,
        shipping_cost,
        shipping_cost_is_unknown,
        coalesce(shipping_cost, 0)    as effective_shipping_cost,
        shipping_ratio,

        coalesce(discount_applied, 0)
            > {{ var('review_discount_pct_threshold', 0.30) }}
        as flag_discount_over_threshold,

        coalesce(shipping_cost, 0) / nullif(order_amount, 0)
            > {{ var('review_shipping_pct_threshold', 0.10) }}
        as flag_shipping_over_threshold,

        discount_is_unknown or shipping_cost_is_unknown
        as flag_source_data_missing
    from enriched

)

select
    *,
    flag_discount_over_threshold
    or flag_shipping_over_threshold
    as requires_review,

    /* Human-readable reason list keeps the review queue self-explanatory. */
    case
        when flag_discount_over_threshold and flag_shipping_over_threshold
            then 'discount_over_30pct;shipping_over_10pct'
        when flag_discount_over_threshold then 'discount_over_30pct'
        when flag_shipping_over_threshold then 'shipping_over_10pct'
        when flag_source_data_missing      then 'source_value_missing'
        else 'none'
    end as review_reason
from flagged
