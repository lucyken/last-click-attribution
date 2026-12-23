with sessions as (
  select * from {{ ref('fct_user_sessions') }}
), 

conversions as (
  select * from {{ ref('stg_checkouts') }}
    where is_successful_order -- this is to exclude un-successful orders.
), 

-- one row per conversion and session that could have contributed to it (a "touchpoint").
conversion_touchpoints as (
  select
  conversions.checkout_id,
  conversions.revenue,
  sessions.session_id,
  row_number() over (partition by conversions.checkout_id order by sessions.session_start) as touchpoint_number,
  count(*) over (partition by conversions.checkout_id) as total_touchpoints,
  from conversions
  inner join sessions on conversions.user_id = sessions.user_id
  -- only count sessions that started before the conversion event, and no more than the lookback window before it.
  and sessions.session_start <= conversions.event_timestamp
  and sessions.session_start >= conversions.event_timestamp - interval '{{ var("attribution_lookback_days") }}' day
),

-- the share of each conversion given to each touchpoint. Every model's weights sum to 1 per conversion.
touchpoint_weights as (
  select
  *,
  if(touchpoint_number = total_touchpoints, 1, 0) as last_touch_weight,
  if(touchpoint_number = 1, 1, 0) as first_touch_weight,
  1.0 / total_touchpoints as linear_weight,
  from conversion_touchpoints
),

session_attribution as (
  select
  session_id,
  count(checkout_id) as conversion_events,
  sum(last_touch_weight) as last_touch_attributed_conversion,
  sum(first_touch_weight) as first_touch_attributed_conversion,
  sum(linear_weight) as linear_attributed_conversion,
  sum(last_touch_weight * revenue) as last_touch_attributed_revenue,
  sum(first_touch_weight * revenue) as first_touch_attributed_revenue,
  sum(linear_weight * revenue) as linear_attributed_revenue,
  from touchpoint_weights
  group by all
),

sessions_with_conversion_events as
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
  sessions.channel,
  -- number of conversions this session was a touchpoint for, under any model.
  coalesce(session_attribution.conversion_events, 0) as conversion_events, 
  coalesce(session_attribution.last_touch_attributed_conversion, 0) as last_touch_attributed_conversion,
  coalesce(session_attribution.first_touch_attributed_conversion, 0) as first_touch_attributed_conversion,
  coalesce(session_attribution.linear_attributed_conversion, 0) as linear_attributed_conversion,
  coalesce(session_attribution.last_touch_attributed_revenue, 0) as last_touch_attributed_revenue,
  coalesce(session_attribution.first_touch_attributed_revenue, 0) as first_touch_attributed_revenue,
  coalesce(session_attribution.linear_attributed_revenue, 0) as linear_attributed_revenue,
  from sessions
  left join session_attribution on session_attribution.session_id = sessions.session_id
  )
  
select 
  *
from sessions_with_conversion_events
order by session_id
