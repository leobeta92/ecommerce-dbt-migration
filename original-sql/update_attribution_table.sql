-- Updates channel_group field in the attribution table for newly added rows.

-- For freshly added records, adds the order attribution based on criteria.

UPDATE `ga4_records.transactions.orders_attribution`
SET channel_group = 
  case
    -- Direct
    when 
    (source = '(direct)' AND medium = 'direct') or
    source = '(direct)' or
    concat(source, " / ", medium) = '(direct) / (none)'
    THEN "Direct"

  -- Paid Shopping
    when concat(source, " / ", medium) = 'google / cpc' AND contains_substr(lower(campaign),'performance max') or 
    concat(source, " / ", medium) = 'google / cpc' AND contains_substr(lower(campaign),'shopping') or 
    medium = 'cross-network' or
    campaign = '(cross-network)'
  THEN "Paid Shopping"

    -- Paid Search 
    when concat(source, " / ", medium) = 'google / cpc' or
    concat(source, " / ", medium) = 'bing / cpc' or
    medium = 'cpc'

  THEN "Paid Search"

  -- Unavailable/Not Set
	when source = '(not set)' or 
  (source = '' AND medium = '') or
  medium = '(unavailable)'
  THEN "(Unavailable/Not Set)"

  -- Email
  when 
    medium = 'email'
    THEN "Email"

  -- SMS
  when medium = 'sms' 
  THEN "SMS"

  -- Affiliates
  when medium = 'affiliate' or
  source = 'rakuten' or
  concat(source, " / ", medium) = 'rakuten / affiliate'
  THEN "Affiliate"

  -- Store Order
  WHEN source = 'store-xyzabc.mybigcommerce.com' or
  source = 'store.shipment.co' or
  source = 'teamsite.storegroup.com' or
  source = 'store.returnscenter.com' or
  source =  'store_company.zendesk.com' or
  THEN "Store Order"

  -- Display
  when source = 'criteo'
  THEN "Display"

  -- Catalog
  source = 'catalog' or
  THEN "Catalog"

  -- Organic Video
  when regexp_contains(source,'youtube') 
  THEN "Organic Video"

  -- Paid Social
  when medium = 'cpm' or
  concat(source, " / ", medium) = 'facebook / cpm'
  THEN "Paid Social"
  -- Organic Social
  
  WHEN medium = 'organic social' or
  concat(source, " / ", medium) = 'facebook.com / referral' or
  concat(source, " / ", medium) = 'instagram.com / referral' or
  concat(source, " / ", medium) = 'reddit.com / referral' or
  concat(source, " / ", medium) = 'pinterest.com / referral' or
  concat(source, " / ", medium) = 'l.facebook.com / referral' or
  concat(source, " / ", medium) = 'm.facebook.com / referral' 
  THEN "Organic Social"

  -- Organic Search 
  when medium = 'organic'
  THEN "Organic Search" 
  
  -- AI Tool
  when contains_substr(source, 'chatgpt') 
  or contains_substr(source,'claude.ai')
  THEN "AI Search/Chatbot"

  ELSE "Referral" 
  END

where channel_group IS NULL;
