-- These are the channel attribution rules that we use for our orders analysis. Note: the landing page is used to identify some mis-attributed transactions. For instance, a ?csrnumber parameter indicates it's a session started by customer service reps, and therefore should not be attributed to Direct, which is what it would be without landing page. Also, some transactions have "direct" attribution, but their landing page clearly shows they were part of some campaign. Therefore, a new bucket of "Direct - Lost Attribution" was created to track separately from Direct, which is when there is truly no traffic source data attached to the event hit.

with cte_traffic_union_source_medium as (
with cte_traffic_union as (
    select
        *
    from {{ ref('int_reference__traffic_attribution_unioned') }}
)
select
    *,
    concat(source," / ",medium) as source_medium
from cte_traffic_union
)
select
    *,
    case

      -- Store Order
  WHEN source =  'store.zendesk.com' or
  contains_substr(landing_page, '?customerservice=')
  THEN "Store Order"

  -- Paid Shopping
    when (source_medium = 'google / cpc' AND contains_substr(campaign,'performance max')) or 
    (source_medium = 'google / cpc' AND contains_substr(campaign,'pmax')) or 
    (source_medium = 'google / cpc' AND contains_substr(campaign,'shopping')) or 
    (source_medium = 'bing / cpc' AND contains_substr(campaign,'shopping')) or
    medium = 'cross-network' or
    campaign = '(cross-network)' or
    (source = '(direct)' and contains_substr(landing_page,'?gad_source=1')) or 
    (source = '(direct)' and contains_substr(landing_page,'?gad=1'))

  THEN "Paid Shopping"

    -- Paid Search 
    when source_medium = 'google / cpc' or
    source_medium = 'bing / cpc' or
    medium = 'cpc' or 
    (source = '(direct)' and contains_substr(landing_page,'?gad_source')) or
    (source = '(direct)' and contains_substr(landing_page,'medium=cpc'))

  THEN "Paid Search"

  -- Unavailable/Not Set
	when source_medium =  '(not set) / (not set)' or 
  (source = '' AND medium = '') or
  medium = '(unavailable)'
  THEN "(Unavailable/Not Set)"

  -- Email
  when 
    medium = 'email' and source != 'substack'
    THEN "Email"

  -- SMS
  when source = 'attentive' OR
  medium = 'sms' 
  THEN "SMS"

  -- Affiliates
  when medium = 'affiliate' or
  source = 'rakuten' or
  source_medium = 'rakuten / affiliate' or 
  source_medium = 'ran / affiliate' or
  contains_substr(landing_page,'medium=affiliate')
  THEN "Affiliate"

  -- Display
  when source = 'criteo'
  THEN "Display"

  -- Catalog
  when source = 'cdn.flipsnack.com' or
  source = 'catalog' or
  source = 'player.flipsnack.com' 
  THEN "Catalog"

  -- Organic Video
  when regexp_contains(source,'youtube') 
  THEN "Organic Video"

  -- Paid Social
  when medium = 'cpm' or
  source_medium = 'facebook / cpm'
  THEN "Paid Social"
  -- Organic Social
  
  WHEN medium = 'organic social' or
  contains_substr(source_medium,'facebook.com / referral') or
  contains_substr(source_medium,'instagram.com / referral') or
  contains_substr(source_medium,'reddit.com / referral') or
  contains_substr(source_medium,'pinterest.com / referral') or
  contains_substr(source_medium,'messenger.com / referral')

  THEN "Organic Social"

  -- Organic Search 
  when medium = 'organic' or
  (source = "(direct)" and contains_substr(landing_page, '?srsltid')) or
  source_medium = 'search.brave.com / referral'
  THEN "Organic Search" 
  
  -- AI Tool
  when contains_substr(source, 'chatgpt') 
  or contains_substr(source,'claude.ai')
  or contains_substr(source,'perplexity')
  or contains_substr(source,'gemini')
  THEN "AI Search/Chatbot"

    -- Direct: Lost Attribution
    when 
    (source_medium in ('(direct) / direct','(direct) / (none)'))
    and contains_substr(landing_page,'?')
    THEN "Direct - Lost Attribution"

    -- Direct
    when 
    (source = '(direct)' AND medium = 'direct') or
    source = '(direct)' or
    source_medium = '(direct) / (none)'
    THEN "Direct"

    -- Shop App
    when
        source in ('shop_app','shop.app','shop-website') 
    then "Shop App"

  ELSE "Referral" 
  END as channel
from cte_traffic_union_source_medium
