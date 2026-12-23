with source as (
  select * from {{ source('main', 'pageviews') }}
),

extract_utms as (
    select 
    id as pageview_id,
    url as raw_url,
    timestamp as event_timestamp,
    anonymous_id as user_id,
    device as device_type,
    -- extracting utm parameters from url standardising all blank string values to null.
    nullif(regexp_extract(url, '[?&]utm_source=([^&]*)',1),'') as utm_source, 
    nullif(regexp_extract(url, '[?&]utm_medium=([^&]*)',1), '') as utm_medium, 
    nullif(regexp_extract(url, '[?&]utm_campaign=([^&]*)',1), '') as utm_campaign, 
    nullif(regexp_extract(url, '[?&]utm_term=([^&]*)',1), '') as utm_term, 
    nullif(regexp_extract(url,'[?&]utm_content=([^&]*)',1),'') as utm_content, 
from source
) 

select 
  * 
from extract_utms
