# Last Click Attribution - Example dbt Project

A small, copyable example of how to build a marketing attribution model with dbt and DuckDB. It turns raw pageviews, checkouts and marketing spend into a table that answers "which channel earned each sale, and what did it cost?".

## About the Data

The example data set is for **Moss & Glass**, a fictional online store selling live terrarium moss (Cushion Moss, Sheet Moss, Mood Moss and Fern Moss). It contains three raw tables in `data/attribution_db.db`:

- `pageviews` - site pageviews with UTM parameters in the URL
- `checkouts` - checkout events, including unsuccessful orders
- `marketing_data` - daily marketing spend and performance by campaign

All data is synthetic.

## Summary of Solution

The project builds three fact models on top of three staging models:

- `fct_user_sessions` groups pageviews into sessions and records the marketing source of each session.
- `fct_user_attribution` gives each session its share of credit for any conversion it led to, under last touch, first touch and linear attribution.
- `fct_channel_performance` adds marketing spend to give spend, sessions, conversions, revenue, CAC and ROAS by day and channel.

```mermaid
flowchart LR
    subgraph Sources
        pageviews[(pageviews)]
        checkouts[(checkouts)]
        marketing_data[(marketing_data)]
    end

    subgraph Staging
        stg_pageviews
        stg_checkouts
        stg_marketing_data
    end

    subgraph Marts
        fct_user_sessions
        fct_user_attribution
        fct_channel_performance
    end

    pageviews --> stg_pageviews
    checkouts --> stg_checkouts
    marketing_data --> stg_marketing_data

    stg_pageviews --> fct_user_sessions
    fct_user_sessions --> fct_user_attribution
    stg_checkouts --> fct_user_attribution
    fct_user_attribution --> fct_channel_performance
    stg_checkouts --> fct_channel_performance
    stg_marketing_data --> fct_channel_performance
```

## How to Build an Attribution Model

The models follow the six steps below. Each step names the file that implements it, so you can copy the pattern into your own project.

### 1. Clean the raw events (`models/staging/`)

Staging models only rename, cast and tidy. No business logic.

- `stg_pageviews` pulls `utm_source`, `utm_medium` and the other UTM parameters out of the URL with a regular expression, and turns blank values into nulls.
- `stg_checkouts` casts revenue from text to a number and adds `is_successful_order`. Only successful orders count as conversions.
- `stg_marketing_data` renames the spend and UTM columns.

### 2. Group pageviews into sessions (`fct_user_sessions`)

Attribution credits *visits*, not individual pageviews, so pageviews are grouped into sessions first:

1. For each pageview, calculate the time since the same user's previous pageview (`lag`).
2. A gap longer than the session timeout (30 minutes) starts a new session.
3. A running count of those session starts gives each pageview a `session_number`.
4. Collapse to one row per session.

### 3. Decide where each session came from (`fct_user_sessions`)

Each session takes the first non-null `utm_source` and `utm_medium` seen in it. The `get_channel` macro (`macros/get_channel.sql`) then maps the pair to a readable `channel`:

| utm_source / utm_medium | channel |
|---|---|
| none | `direct` |
| any / `email` | `email` |
| any / `social` | `paid_social` |
| `youtube` / `cpc` | `paid_video` |
| any other / `cpc` | `paid_search` |
| any / `referral` | `referral` |

Edit the macro to match your own UTM conventions.

### 4. Match conversions to the sessions that led to them (`fct_user_attribution`)

Each successful checkout is joined to every session by the same user that started **before** the checkout and **within the lookback window** (30 days). Each matching session is a *touchpoint* for that conversion.

### 5. Share out the credit (`fct_user_attribution`)

Each touchpoint gets a weight per attribution model. The weights for one conversion always sum to 1, so conversions are never double counted.

| Model | Rule |
|---|---|
| Last touch (last click) | All credit to the last session before the conversion |
| First touch | All credit to the first session in the lookback window |
| Linear | Credit split equally across every session in the window |

Revenue is shared the same way (weight x order revenue). The weights are then summed back up to one row per session.

### 6. Add spend and report by channel (`fct_channel_performance`)

Spend is recorded per day and source/medium, not per session, so it is **not** joined onto session rows (that would repeat it for every session and overstate it). Instead, spend and session results are each summarised to day, source and medium and then combined. From there:

- CAC = spend / last touch conversions
- ROAS = last touch revenue / spend

Conversions with no session in the lookback window are kept in an `unattributed` channel so totals always match the checkouts table.

## Assumptions

- A checkout without a numeric revenue value (null or "Unknown") is not a successful order.
- Sessions time out after 30 minutes of inactivity. A change of UTM source mid-visit does not start a new session.
- The lookback window is 30 days, measured from the start of the session to the checkout.
- Attributed conversions and revenue are reported on the date of the session that earned the credit, not the date of the checkout.
- Spend is joined on `utm_source` and `utm_medium` only. Campaign level UTMs are too inconsistent between the pageviews and the marketing data to join on.
- Checkouts with no `user_id` cannot be matched to a session and are reported as `unattributed`.
- Most users in this data set have a single session, so the three attribution models give almost identical results here. They will differ on real data.

The session timeout and lookback window are variables in `dbt_project.yml`:

```yml
vars:
  session_timeout_seconds: 1800
  attribution_lookback_days: 30
```

## How to Run

1. **Set up the environment**

Recommended to run in python 3.11 and install requirements via pip.

```console
pip install -r requirements.txt
```

Ensure the profiles.yml file has the correct path to the db file.

```yml
attribution_example:
  target: prod
  outputs:
    prod:
      type: duckdb
      path: "./data/attribution_db.db"
      threads: 1
```

2. **Build the models and run the tests**

Run from the root of the project.

```console
dbt build
```

To build a single model and everything upstream of it:

```console
dbt build --select +fct_user_sessions
```

Note: the models are built into `data/attribution_db.db`, so git will show that file as modified after a build.

3. **Explore the results**

```console
duckdb ./data/attribution_db.db
```

Last click performance by channel:

```sql
select
  channel,
  round(sum(total_spend), 2) as spend,
  sum(sessions) as sessions,
  sum(last_touch_conversions) as conversions,
  sum(last_touch_revenue) as revenue,
  round(sum(total_spend) / nullif(sum(last_touch_conversions), 0), 2) as cac,
  round(sum(last_touch_revenue) / nullif(sum(total_spend), 0), 2) as roas
from fct_channel_performance
group by all
order by conversions desc;
```

| channel | spend | sessions | conversions | revenue | cac | roas |
|---|---|---|---|---|---|---|
| email | 4634.96 | 372 | 37 | 1048.00 | 125.27 | 0.23 |
| paid_social | 9075.33 | 338 | 34 | 1014.00 | 266.92 | 0.11 |
| referral | 0.00 | 383 | 33 | 964.00 | 0.00 | |
| direct | 0.00 | 379 | 30 | 888.00 | 0.00 | |
| paid_search | 4740.32 | 210 | 22 | 624.00 | 215.47 | 0.13 |
| paid_video | 4434.31 | 156 | 11 | 308.00 | 403.12 | 0.07 |
| unattributed | 0.00 | 0 | 7 | 198.00 | 0.00 | |

## Tests

`dbt build` runs the tests alongside the models. As well as the usual unique and not null checks, three reconciliation tests in `tests/` make sure nothing is lost or double counted:

- `assert_sessions_reconcile` - every pageview belongs to exactly one session.
- `assert_conversions_reconcile` - every successful checkout is counted exactly once under each attribution model.
- `assert_spend_reconciles` - total spend in the channel report equals total spend in the marketing data.
