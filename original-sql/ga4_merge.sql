-- Pulling data from GA4 to merge with a table that stores order attribution for each order.
-- Note: this can be considered legacy code. I created this query early on. I prefer using CTEs over subqueries, so this will be modified to reflect that structure. The logic stays the same, however.

MERGE `ga4_records.transactions.orders_attribution` as hf
USING (
SELECT 
  order_id,
  source,
  medium,
  campaign,
  device,
FROM (
  -- Querying the GA4 source connection to pull the order attribution of a rolling 2-day period. The attribution data may settle in 24-48 hours, so a rolling period helps catch those changes.

SELECT 
  (SELECT value.string_value FROM UNNEST(event_params) where key = 'transaction_id') as order_id,
   session_traffic_source_last_click.cross_channel_campaign.source as source,
   session_traffic_source_last_click.cross_channel_campaign.medium as medium,
   session_traffic_source_last_click.cross_channel_campaign.campaign_name as campaign,
   device.category as device,
  --  Purchase events are sometimes fired twice, so this code ranks duplicate order IDs and prioritizes those that are not labeled direct.
   row_number() over (
    partition by (SELECT value.string_value FROM UNNEST(event_params) where key = 'transaction_id')
    order by (
      case
        when session_traffic_source_last_click.cross_channel_campaign.source = '(direct)' THEN 2
        ELSE 1
      END
    ),
    event_date DESC
   ) as row_num
FROM `ga4_source.events_*` where 
  event_name = 'purchase' AND
  _TABLE_SUFFIX between format_date('%Y%m%d',date_sub(current_date(), interval 2 day)) AND format_date('%Y%m%d',date_sub(current_date(), interval 1 day))
  -- This qualify statement keeps one row per order ID, which is necessary for the upsert logic below.
QUALIFY row_num = 1
)
) as ga 
on ga.order_id = hf.order_id

-- If the order attribution data changes for an order ID, then the information will update with the latest attribution information.
WHEN MATCHED AND hf.source != ga.source AND hf.medium != ga.medium AND hf.campaign != ga.campaign  THEN
UPDATE SET 
  source = ga.source,
  medium = ga.medium,
  campaign = ga.campaign,
  device = ga.device,
  last_updated = current_datetime()

-- If the order ID doesn't exist, then insert into table.
WHEN NOT MATCHED THEN 
  INSERT (order_id, source, medium, campaign, device, last_updated, landing_page)
  VALUES (ga.order_id, ga.source, ga.medium, ga.campaign, ga.device, current_datetime(), null)
