{{
  config(
    materialized='view'
  )
}}

with pageviews as (
  select * from {{ ref('stg_pageviews') }}
), 

session_numbers as (
    select
    *, 
    -- this establishes the session number for each user - using rows unbounded preceding and current row to count all previous sessions for the user_id.
    SUM(
      if(seconds_since_last_event < 1800 or seconds_since_last_event is null, 0, 1)
    )
    OVER (PARTITION BY user_id ORDER BY event_timestamp rows between unbounded preceding and current row) AS session_number
    from pageviews
), 
  
utm_values as (
  select 
    user_id || '_' || session_number AS session_id,
    user_id, 
    session_number,
    raw_url,
    min(event_timestamp) over (partition by session_id) AS session_start,
    max(event_timestamp) over (partition by session_id) AS session_end,
    max(session_number) over (partition by user_id) as total_user_sessions,
  -- use window functions to capture the first non null utm value captured for each session. 
    first_value(utm_source) over (partition by session_id  rows between unbounded preceding and unbounded following ) as utm_source, 
    first_value(utm_medium) over (partition by session_id  rows between unbounded preceding and unbounded following) as utm_medium,
  from session_numbers
), 
  
  
sessions as (
  select 
    session_id, 
    user_id, 
    session_number, 
    session_start, 
    session_end, 
    total_user_sessions, 
    utm_source, 
    utm_medium,
    count(*) as pageviews,
    count(distinct raw_url) as pages_visited
  from utm_values
  group by all
)


select * from sessions