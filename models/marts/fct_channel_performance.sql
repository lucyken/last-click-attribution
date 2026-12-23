with attribution as (
  select * from {{ ref('fct_user_attribution') }}
),

conversions as (
  select * from {{ ref('stg_checkouts') }}
    where is_successful_order
),

--only using source medium for spend as more granular level data contains inconsistent data.  
marketing_summary as (
  select 
  campaign_date as activity_date, 
  utm_source,
  utm_medium,
  {{ get_channel('utm_source', 'utm_medium') }} as channel,
  sum(spend) as total_spend,
  sum(impressions) as impressions,
  sum(clicks) as clicks,
  from {{ ref('stg_marketing_data') }}
  group by all 
), 

-- conversions and revenue are reported on the date of the session that earned the credit.
session_summary as (
  select
  session_start_date as activity_date,
  utm_source,
  utm_medium,
  channel,
  count(*) as sessions,
  sum(last_touch_attributed_conversion) as last_touch_conversions,
  sum(first_touch_attributed_conversion) as first_touch_conversions,
  sum(linear_attributed_conversion) as linear_conversions,
  sum(last_touch_attributed_revenue) as last_touch_revenue,
  sum(first_touch_attributed_revenue) as first_touch_revenue,
  sum(linear_attributed_revenue) as linear_revenue,
  from attribution
  group by all
),

-- conversions with no session in the lookback window (e.g. no user_id on the checkout).
-- kept as their own "unattributed" channel so totals reconcile to the checkouts table.
unattributed_conversions as (
  select
  conversions.event_timestamp::DATE as activity_date,
  count(*) as conversions,
  sum(conversions.revenue) as revenue,
  from conversions
  where not exists (
    select 1 from attribution
    where attribution.user_id = conversions.user_id
    and attribution.session_start <= conversions.event_timestamp
    and attribution.session_start >= conversions.event_timestamp - interval '{{ var("attribution_lookback_days") }}' day
  )
  group by all
),

unioned as (
  select activity_date, utm_source, utm_medium, channel,
    total_spend, impressions, clicks,
    0 as sessions,
    0 as last_touch_conversions, 0 as first_touch_conversions, 0 as linear_conversions,
    0 as last_touch_revenue, 0 as first_touch_revenue, 0 as linear_revenue,
  from marketing_summary

  union all

  select activity_date, utm_source, utm_medium, channel,
    0, 0, 0,
    sessions,
    last_touch_conversions, first_touch_conversions, linear_conversions,
    last_touch_revenue, first_touch_revenue, linear_revenue,
  from session_summary

  union all

  select activity_date, null, null, 'unattributed',
    0, 0, 0,
    0,
    conversions, conversions, conversions,
    revenue, revenue, revenue,
  from unattributed_conversions
),

channel_performance as (
  select
  md5(concat_ws('|', activity_date::VARCHAR, coalesce(utm_source, ''), coalesce(utm_medium, ''), channel)) as channel_performance_id,
  activity_date,
  utm_source,
  utm_medium,
  channel,
  sum(total_spend) as total_spend,
  sum(impressions) as impressions,
  sum(clicks) as clicks,
  sum(sessions) as sessions,
  sum(last_touch_conversions) as last_touch_conversions,
  sum(first_touch_conversions) as first_touch_conversions,
  sum(linear_conversions) as linear_conversions,
  sum(last_touch_revenue) as last_touch_revenue,
  sum(first_touch_revenue) as first_touch_revenue,
  sum(linear_revenue) as linear_revenue,
  from unioned
  group by all
)

select
  *,
  -- last click cost per acquisition and return on ad spend. Null where there is nothing to divide by.
  total_spend / nullif(last_touch_conversions, 0) as last_touch_cac,
  last_touch_revenue / nullif(total_spend, 0) as last_touch_roas,
from channel_performance
order by activity_date, channel, utm_source
