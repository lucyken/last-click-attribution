with source as (
  select * from {{ source('main', 'marketing_data') }}
)

select 
id as campaign_id,
date as campaign_date, 
marketing_channel,
campaign_name,

impressions, 
clicks, 
spend, 
currency_code, 

utm_source, 
utm_medium,
utm_campaign,
utm_term,
utm_content, 

from source
