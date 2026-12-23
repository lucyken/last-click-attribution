-- Total spend in the channel report must equal total spend in the marketing data.
-- Returns a row if spend has been dropped or double counted.
with expected as (
  select sum(spend) as spend from {{ ref('stg_marketing_data') }}
),

actual as (
  select sum(total_spend) as spend from {{ ref('fct_channel_performance') }}
)

select expected.spend as expected_spend, actual.spend as actual_spend
from expected
cross join actual
where abs(expected.spend - actual.spend) > 0.01
