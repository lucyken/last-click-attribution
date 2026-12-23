-- Every successful checkout must be counted exactly once under each attribution model
-- (including the 'unattributed' channel). Returns a row if any model's total is off.
with expected as (
  select count(*) as conversions, sum(revenue) as revenue
  from {{ ref('stg_checkouts') }}
  where is_successful_order
),

actual as (
  select
    sum(last_touch_conversions) as last_touch_conversions,
    sum(first_touch_conversions) as first_touch_conversions,
    sum(linear_conversions) as linear_conversions,
    sum(last_touch_revenue) as last_touch_revenue,
    sum(first_touch_revenue) as first_touch_revenue,
    sum(linear_revenue) as linear_revenue
  from {{ ref('fct_channel_performance') }}
)

select *
from expected
cross join actual
where abs(expected.conversions - actual.last_touch_conversions) > 0.001
   or abs(expected.conversions - actual.first_touch_conversions) > 0.001
   or abs(expected.conversions - actual.linear_conversions) > 0.001
   or abs(expected.revenue - actual.last_touch_revenue) > 0.01
   or abs(expected.revenue - actual.first_touch_revenue) > 0.01
   or abs(expected.revenue - actual.linear_revenue) > 0.01
