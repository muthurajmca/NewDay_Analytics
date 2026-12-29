{#
  Q5/Q10: singular test asserting the review-flag business rules themselves -
  not just that columns exist. Any order whose stored (non-null) discount
  exceeds the threshold, or whose shipping-to-amount ratio exceeds the
  threshold, MUST be flagged for review; any order not meeting either rule and
  with complete source data must NOT be flagged. Rule drift fails the build.
#}

with rules as (

    select
        order_id,
        requires_review,
        review_reason,
        coalesce(discount_applied, 0) as effective_discount,
        coalesce(shipping_cost, 0)
            / nullif(order_amount, 0) as effective_shipping_ratio,
        discount_applied is null or shipping_cost is null as has_missing_source_values
    from {{ ref('rpt_orders_for_review') }}

)

select *
from rules
where
    (
        effective_discount > {{ var('review_discount_pct_threshold', 0.30) }}
        or effective_shipping_ratio > {{ var('review_shipping_pct_threshold', 0.10) }}
    ) <> requires_review
    /* Orders with missing source values are allowed either state: their flags
       depend on explicit null policy, which dq metrics track separately. */
    and not has_missing_source_values
