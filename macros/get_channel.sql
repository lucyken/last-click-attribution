{#
  Maps a utm source / medium pair to a readable marketing channel.
  Edit this mapping to match your own utm conventions.
#}
{% macro get_channel(utm_source, utm_medium) %}
  case
    when {{ utm_source }} is null and {{ utm_medium }} is null then 'direct'
    when {{ utm_medium }} = 'email' then 'email'
    when {{ utm_medium }} = 'social' then 'paid_social'
    when {{ utm_medium }} = 'cpc' and {{ utm_source }} = 'youtube' then 'paid_video'
    when {{ utm_medium }} = 'cpc' then 'paid_search'
    when {{ utm_medium }} = 'referral' then 'referral'
    else 'other'
  end
{% endmacro %}
