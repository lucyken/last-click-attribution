with pageviews as (
  select * from {{ ref('stg_pageviews') }}
), 

-- time between a pageview and the user's previous pageview, used to find session boundaries.
pageview_gaps as (
    select
    *,
    extract(epoch from (event_timestamp - lag(event_timestamp) over (partition by user_id order by event_timestamp))) as seconds_since_last_event,
    from pageviews
),

session_numbers as (
    select
    *, 
    -- this establishes the session number for each user (starting at 1) - a running count of the session boundaries seen so far for the user_id.
    1 + SUM(
      if(seconds_since_last_event < {{ var('session_timeout_seconds') }} or seconds_since_last_event is null, 0, 1)
    )
    OVER (PARTITION BY user_id ORDER BY event_timestamp rows between unbounded preceding and current row) AS session_number
    from pageview_gaps
), 
  
utm_values as (
  select 
    user_id || '_' || session_number AS session_id,
    user_id, 
    session_number,
    raw_url,
    min(event_timestamp) over (partition by user_id, session_number) AS session_start,
    max(event_timestamp) over (partition by user_id, session_number) AS session_end,
    max(session_number) over (partition by user_id) as total_user_sessions,
  -- use window functions to capture the first non null utm value captured for each session. 
    first_value(utm_source ignore nulls) over (partition by user_id, session_number order by event_timestamp rows between unbounded preceding and unbounded following) as utm_source, 
    first_value(utm_medium ignore nulls) over (partition by user_id, session_number order by event_timestamp rows between unbounded preceding and unbounded following) as utm_medium,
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
    {{ get_channel('utm_source', 'utm_medium') }} as channel,
    count(*) as pageviews,
    count(distinct raw_url) as pages_visited
  from utm_values
  group by all
)


select * from sessions
