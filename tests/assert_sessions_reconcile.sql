-- Every pageview must belong to exactly one session.
-- Returns a row if the session pageview counts do not add up to the pageviews table.
with expected as (
  select count(*) as pageviews from {{ ref('stg_pageviews') }}
),

actual as (
  select sum(pageviews) as pageviews from {{ ref('fct_user_sessions') }}
)

select expected.pageviews as expected_pageviews, actual.pageviews as actual_pageviews
from expected
cross join actual
where expected.pageviews != actual.pageviews
