-- This is an incremental table of all traffic sources that have ever visited our site, whether or not those sources converted. This creates a master record that we can apply channel attribution rules/logic to. Those channels can be used in place of GA4's more rigid channel definitions. If running incrementally, this looks back at a rolling 7-day period of our GA4 events. If materializing it for the first time or if it needs to be fully refreshed, it will look at historical transactions (from BigCommerce).

{{
  config(
    materialized='incremental',
    unique_key=['source', 'medium', 'campaign', 'landing_page'],
    incremental_strategy='merge'
  )
}}

with cte_orders_attribution as (
  select 
  coalesce(lower(source),"(not set)") as source,
  coalesce(lower(medium),"(not set)") as medium,
  coalesce(lower(campaign),"(not set)") as campaign,
  coalesce(lower(landing_page),"(not set)") as landing_page
  from {{ ref('stg_ga4__orders_attribution') }}
  {% if is_incremental() %}
    where date(last_updated) between date_sub(current_date(), interval 7 day) and date_sub(current_date(), interval 1 day)
  {% endif %}
),

cte_ga4_events as (
  select 
  coalesce(lower(session_traffic_source_last_click.cross_channel_campaign.source),"(not set)") as source,
  coalesce(lower(session_traffic_source_last_click.cross_channel_campaign.medium),"(not set)") as medium,
  coalesce(lower(session_traffic_source_last_click.cross_channel_campaign.campaign_name),"(not set)") as campaign,
  case
    when event_name = 'session_start' then coalesce(lower((SELECT value.string_value FROM UNNEST(event_params) where key = 'page_location')),"(not set)")
    else null
  end as landing_page,
    from {{ ref('stg_ga4__raw_events') }}
    where (event_name = 'session_start' OR event_name = 'purchase')  
  {% if is_incremental() %}
    and date(partition_date) between date_sub(current_date(), interval 7 day) and date_sub(current_date(), interval 1 day)
  {% endif %}
)

{% if not is_incremental() %}
,  cte_historical as (
  select 
  coalesce(lower(source),"(not set)") as source,
  coalesce(lower(medium),"(not set)") as medium,
  coalesce(lower(campaign),"(not set)") as campaign,
  coalesce(lower(landing_page),"(not set)") as landing_page
  from {{ source('transactions', 'orders_table') }}
)
{% endif %}

select 
    source, 
    medium, 
    campaign, 
    landing_page
from cte_orders_attribution

union distinct

select 
    source, 
    medium, 
    campaign, 
    landing_page
from cte_ga4_events

{% if not is_incremental() %}
union distinct
select 
    source, 
    medium, 
    campaign, 
    landing_page
from cte_historical
{% endif %}