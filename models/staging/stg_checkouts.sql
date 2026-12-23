with source as (
  select * from {{ source('main', 'checkouts') }}
)

select 
  id as checkout_id,
  timestamp as event_timestamp,
  anonymous_id as user_id,
  product,
  -- revenue arrives as text. Anything that is not numeric (null or "Unknown") becomes null.
  try_cast(revenue as decimal(18, 2)) as revenue, 
  currency_code, 
  -- assumption: a checkout without a numeric revenue value is not a successful order.
  -- if the source system exposes an order status, use that here instead.
  try_cast(revenue as decimal(18, 2)) is not null as is_successful_order,
from source
