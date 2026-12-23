{% set if_null_blank_filter = "" %}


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
    regexp_extract_all(url, '[?&](utm_[^=]+)=([^&]*)') as url_params, 
    -- extracting utm parameters from url standardising all blank sting values to null.
    nullif(regexp_extract(url, '[?&]utm_source=([^&]*)',1),'') as utm_source, 
    nullif(regexp_extract(url, '[?&]utm_medium=([^&]*)',1), '') as utm_medium, 
    nullif(regexp_extract(url, '[?&]utm_campaign=([^&]*)',1), '') as utm_campaign, 
    nullif(regexp_extract(url, '[?&]utm_term=([^&]*)',1), '') as utm_term, 
    nullif(regexp_extract(url,'[?&]utm_content=([^&]*)',1),'') as utm_content, 

  -- this is used to calculate time between events to determine session boundaries downstream.
    extract(epoch from (timestamp - LAG(timestamp) over(partition by user_id order by event_timestamp))) as seconds_since_last_event,
from source
) 

select 
  * 
from extract_utms
