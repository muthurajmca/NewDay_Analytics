/*
  Subscription ledger.

  Key reconciliation fact: this file keys customers numerically (1..100) while
  the customer dimension uses CUSTxxx strings. We therefore derive a conformant
  `customer_id` ('CUST' || lpad(num,3,'0')) and KEEP the raw numeric as
  `source_customer_number`. Advantage: the join becomes correct AND the
  unmatched population stays quantifiable - dq_reconciliation counts orphans
  (subscriptions pointing at customers absent from the dimension) rather than
  dropping rows silently.
*/
with source as (

    select * from {{ ref('raw_subscription') }}

),

typed as (

    select
        cast(customer_id as integer)                    as source_customer_number,
        cast(subscription_id as varchar)                 as subscription_id,
        lower(trim(cast(plan_type as varchar)))            as plan_type,
        cast(subscription_start_date as date)            as subscription_start_date,
        cast(subscription_end_date as date)              as subscription_end_date,
        cast(monthly_fee as numeric(10,2))               as monthly_fee,
        lower(trim(cast(status as varchar)))            as status
    from source

)

select
    'CUST' || lpad(cast(source_customer_number as varchar), 3, '0') as customer_id,
    *,
    status = 'active' as is_active_subscription
from typed
