{{
  config(
    materialized='view'
  )
}}

with sessions as (
  select * from {{ ref('fct_user_sessions') }}
), 

--only using source medium for attribution  and spend as more granular level data contains inconsistent data.  
marketing_summary as (
  select 
  campaign_date, 
  utm_source,
  utm_medium,
  sum(spend) as total_spend,
  from {{ ref('stg_marketing_data') }}
  group by all 
  
), 

conversions as (
  select * from {{ ref('stg_checkouts') }}
    where revenue is not null -- this is to exclude un- successful orders.
), 

sessions_with_conversion_and_marketing_events as
(
  select 
  sessions.session_id,
  sessions.user_id,
  sessions.session_number,
  sessions.session_start,
  sessions.session_start::DATE as session_start_date, 
  sessions.session_end, 
  sessions.total_user_sessions, 
  sessions.utm_source,
  sessions.utm_medium,
  marketing_summary.total_spend,
  count(conversions.checkout_id) as conversion_events, 
  sum(conversions.revenue) as revenue
  from sessions
  left join conversions on conversions.user_id = sessions.user_id and 
  -- only count sessions that occurred 30 days before the conversion event.
  conversions.event_timestamp between   conversions.event_timestamp - INTERVAL 30 DAY and sessions.session_end    
  left join marketing_summary on marketing_summary.utm_source = sessions.utm_source and marketing_summary.utm_medium = sessions.utm_medium and marketing_summary.campaign_date = sessions.session_start::DATE
  group by all 
  )
  
select 
  *, 
  if(session_number = total_user_sessions, 1,0) as last_touch_attributed_conversion,
  if(session_number = 0, 1,0) as first_touch_attributed_conversion,
  divide(1.0, total_user_sessions+1) as linear_attributed_conversion,
from sessions_with_conversion_and_marketing_events
order by session_id
