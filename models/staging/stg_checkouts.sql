with source as (
  select * from {{ source('main', 'checkouts') }}
)

select 
  id as checkout_id,
  timestamp as event_timestamp,
  anonymous_id as user_id,
  product,
  -- transforming revenue to decimal and handling unknown values as null needs more investigation. Should implement a test to ensure all values are either numeric, null or "unknown" if cannot be handled at source. 
  if(revenue = 'Unknown', null, cast(revenue as decimal)) as revenue, 
  currency_code, 
from source
