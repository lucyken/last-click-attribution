---
title: "How to build a data model for attribution (without boxing yourself in)"
description: "Common pitfalls when building marketing attribution, and the general layers to build before any touch model."
tags:
  - attribution
  - dbt
  - data-modelling
---

A general guide to some of the common pitfalls I have come across when building attribution, from my work in data and modelling.

It has a companion [example dbt project](https://github.com/lucyken/last-click-attribution) with sample data that you can copy.

## Who this is for, and why attribution is hard

This guide is for the person who has just inherited marketing attribution: a head of data or data lead without a marketing background, or the first marketing data hire. You are probably at a start-up or scale-up that spends heavily on marketing and very little on the data that explains that spend.

The starting point is usually the same. The company has migrated between tools more than once. Amplitude, GA and some home-built tracking run side by side and disagree. Engineering has not been asked to care about the events marketing needs. And everyone expects the answer to be magically ready.

Attribution models rarely fail because of the attribution logic. They fail because of what sits underneath:

- events captured incorrectly
- quality issues nobody owns
- systems that changed mid-year
- a succession of marketing heads, each with a different strategy and naming convention

The payoff is real. I have seen this work uncover an unexpected shift in traffic, and prove the value of marketing channels to the exec team.

Start now, even if it is imperfect. You usually cannot replay events, so history only begins on the day you capture correctly. The sooner that day is, the sooner you have a trend worth trusting.

## Build general first

The most common mistake is to build “the last-click model”. The second is not to build at all: to rely on what the ad platforms and outside tools report, look at aggregated numbers, and never invest in the granular data underneath.

Build a general foundation instead, and treat the touch model as the last and smallest step.

1. **Combine your sources.** Bring pageviews, conversions and spend into staging models that only rename, cast and tidy. Where two tools record the same thing, combine them here.
2. **Create your own taxonomy.** Much of the pre-work is deciding what to group together and what to call it. Do that once, before you look at what each platform calls things, and put the logic in macros so every source is classified the same way.
3. **Build the session layer.** One row per session, with where that session came from. Everything else depends on this table, and it forces the real questions. What is a session for you? What counts as a new customer? What happens to logged-out users?
4. **Get spend right, and keep it right.** An accurate view of spend is hard work, and keeping every spend source up to date is harder. It is arguably the most important part of the equation, because every cost per acquisition and return on ad spend figure rests on it.
5. **Add touch models on top.** Join each conversion to every session by that user inside the lookback window. Each match is a touchpoint, and a touch model is only a weighting of those touchpoints.

### Spend: summarise, then combine

Spend is recorded per day and source, not per session. Summarise spend and sessions separately to the same grain (day, source, medium) and then combine them. Joining spend onto session rows repeats it and overstates it. Add a test that total spend in the report equals total spend in the source.

### Touch models are one line each

```sql
if(touchpoint_number = total_touchpoints, 1, 0) as last_touch_weight,
if(touchpoint_number = 1, 1, 0)                 as first_touch_weight,
1.0 / total_touchpoints                         as linear_weight,
```

The weights sum to 1 for each conversion, so nothing is double counted. Start with last touch. First touch and linear are then one extra line each, not a rebuild.

The example project is written in dbt and runs on DuckDB, so you can try it without a warehouse. I use BigQuery day to day, and the approach should work on any warehouse.

## Define source, medium, channel and campaign

Before any modelling, agree what the words mean.

- **Source** is where the visit came from: google, meta, a newsletter.
- **Medium** is the type of traffic: cpc, email, referral.
- **Channel** is your own grouping of source and medium pairs. Most reporting happens at this level.
- **Campaign** is the specific activity within a channel.

Source and medium arrive from the platforms. Channel is yours to define, and it is where the value is.

### A starter channel list

| Channel | Typical source / medium |
| --- | --- |
| Paid search | google or bing / cpc |
| Paid social | meta, tiktok, linkedin / paid social |
| Paid video | youtube / cpc |
| Display | any / display |
| Affiliates | any / affiliate |
| Email | any / email |
| Organic search | google or bing / organic |
| Organic social | any / social |
| Referral | any / referral |
| Direct | no source and no medium |
| Unmapped | anything that matches nothing |

### Keep the mapping in one place

The mapping can work as rules in a macro, or as a sheet: a dbt seed file or a reference document maintained by whichever team supports the process. Macro rules suit patterns, such as any medium of email being the email channel. A sheet suits a list that changes often, with one row per source and medium pair:

```csv
utm_source,utm_medium,channel
google,cpc,paid_search
youtube,cpc,paid_video
meta,paid_social,paid_social
newsletter,email,email
```

Either way, standardise the raw values first (lower case, trimmed, blanks to null) and have every model use the same mapping. With a sheet, adding a channel is a one-line change that marketing can review. The example project uses macro rules.

### Plan for UTMs that match nothing

Unmatched UTMs will appear, often after a new campaign launches or an agency changes a naming convention. Do not let them fall silently into “other”. Give them an explicit `unmapped` channel, report the unmapped pairs with their sessions and spend, and agree who reviews that list and how often. If the same gaps keep appearing, the fix is upstream: a naming convention that campaign owners follow.

### Use click IDs when UTMs are missing

Ad platforms append their own identifier to the landing page URL, and it often survives when UTMs have been left off. Extract these in staging alongside the UTMs. Use them as a fallback, only when source and medium are both empty.

| Parameter | Platform | What you can infer |
| --- | --- | --- |
| `gclid` | Google Ads | Source is google and the click was paid. It does not say whether it was search, shopping, display or YouTube. |
| `fbclid` | Meta | Source is Facebook or Instagram. Meta adds it to organic links as well as ads, so paid or organic is unknown. |
| `msclkid` | Microsoft Ads | Source is bing and the click was paid. |
| `ttclid` | TikTok | Source is tiktok. |

```sql
case
  when utm_source is not null then lower(trim(utm_source))
  when gclid is not null then 'google'
  when fbclid is not null then 'meta'
  when msclkid is not null then 'bing'
end as source
```

Treat the result as a guess and label it as one. Keep a column recording whether the channel came from UTMs or was inferred from a click ID, so you can see how much of your reporting rests on inference. The example project does not include this fallback, so add it if your UTMs are patchy.

## Review the tracking before you model

Review how the data is captured before touching a model. Work through this with the team that owns tracking, which is usually engineering. You cannot fix capture from the warehouse.

1. **Agree what problem you are solving.** Ask what the business most wants from this work. Often the honest answer is that marketing’s tools and teams disagree. The model is unlikely to settle that argument on its own. What it can do is become the agreed baseline everyone measures against.
2. **Know what each tool cannot see.** Product analytics tools such as Amplitude do not track users who opt out of cookies, so they undercount. Ad platforms each report their own view with their own attribution window.
3. **Set a hierarchy of sources.** The tools will disagree. Decide in advance which source takes priority for each measure, and write it down. Some companies prioritise the bigger spend channels or others smaller channels.
4. **When you are unsure of the impact, get a second opinion.** Where tracking cannot tell you what a channel contributed, use evidence that does not depend on user-level tracking. A post-purchase survey asks customers directly how they heard about you, and you can add one once the model is in place. A regression-based approach such as marketing mix modelling is another check.

Meta deserves particular care. Since Apple’s iOS 14.5 privacy change, Meta receives less data from iPhone users who opt out of tracking. It [fills some of that gap with statistical modelling](https://developers.facebook.com/blog/post/2021/01/19/actions-partners-mobile-web-advertisers/) and defaults to a 7-day click and 1-day view attribution window. Its numbers will not match yours, and they are not meant to.

## Define a session, and build your own ID if you need to

A session is the unit attribution credits, so its definition matters more than the touch model you put on top.

**Start from the standard, then adapt.** The common default is 30 minutes of inactivity. [GA4](https://support.google.com/analytics/answer/12798876) uses it, and so does [Amplitude](https://amplitude.com/docs/data/sources/instrument-track-sessions) on web. That suits an ecommerce store. For a SaaS product, a daily log-in may be the more useful unit.

**Expect the tools’ own session IDs to fall short.** Cross-device journeys are not always joined up, and client-side tracking loses users. Server-side tracking can capture more. Some tools connect a logged-out visitor to their later log-in, but you may need to do that stitching yourself in the models.

**Build your own session ID when you need to.** The example project does this. A gap longer than the timeout starts a new session, and the ID is the user ID plus a running session number. It keys on a single anonymous ID, so extend it if you need to join logged-out and logged-in activity.

**Define a new customer.** This matters less for attribution itself than for what follows: return on ad spend, lifetime value against acquisition cost, and how you split budget between retargeting and new-customer spend. A common rule is to treat a customer as new again after one to two years of inactivity.

## Choose a lookback window by running both

The lookback window is how far back from a conversion you look for sessions that can take credit. There is no correct value, only one that fits how your customers buy.

**Run both before you choose.** Build the model with a 7-day window and a 30-day window and compare the channel results side by side. Because the window is a single variable, this is a re-run, not a rebuild. Where the two agree, the choice does not matter. Where they differ, you have found the channels the decision affects, and that is the conversation to have with marketing.

**Expect the answer to vary by business.** A considered purchase or a SaaS trial can take weeks from first visit to conversion. An impulse consumer purchase may take minutes.

**Either extreme over-attributes to certain sources.** Too short a window favours whatever customers touch last before buying, and pushes longer journeys into unattributed. Too long a window gives credit to visits that had little to do with the sale.

Then agree one standard with marketing and use it everywhere. If different reports use different windows, they will never reconcile and erode trust in the data.

## Use the template

The [example project](https://github.com/lucyken/last-click-attribution) is the template. It is a small, working dbt project with sample data: staging, sessions, touchpoints, spend and a channel report, with tests that confirm nothing is lost or double counted.

What makes it reusable is that the decisions are held in a few places, not scattered through the SQL:

- one macro, `get_channel`, that maps source and medium to a channel, called by both the session and spend models
- the session timeout and the lookback window, as variables

There are two ways to use it.

- **Replace the data.** Point the staging models at your own pageviews, conversions and spend. Then change the mapping and the two variables to fit your business.
- **Use it as a reference for AI tools.** Give the repository to your coding assistant as a worked example, and ask it to build the equivalent against your own sources.
