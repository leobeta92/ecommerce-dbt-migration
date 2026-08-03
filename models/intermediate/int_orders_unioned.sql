with cte_union as (
select
    order_id,
    email,
    order_status,
    order_date,
    coalesce(order_source,"(not set)") as order_source,
    payment_status,
    payment_method_type,
    sub_total + sub_total_discount as sub_total_without_discounts,
    sub_total as sub_total_with_discounts,
    shipping_with_discount as shipping,
    quantity,
    total_tax_set,
    cogs,
    sub_total_refunds + shipping_refunds as total_refunds,
    coupons_used,
    sub_total_discount as sub_total_discounts,
    free_shipping_order,
    coalesce(lower(source),"(not set)") as source,
    coalesce(lower(medium),"(not set)") as medium,
    coalesce(lower(campaign),"(not set)") as campaign,
    channel,
    coalesce(lower(device),"(not set)") as device,
    coalesce(lower(landing_page),"(not set)") as landing_page,
    skus_bought,
    products_bought
  from {{ ref('int_shopify__orders') }}

  UNION ALL

select 
      order_id,
      email,
      order_status,
      order_date,
      coalesce(order_source,"(not set)") as order_source,
      payment_status,
      payment_method_type,
      cast(sub_total_without_discounts as FLOAT64) AS sub_total_without_discounts,
      cast(sub_total_with_discounts as FLOAT64) AS sub_total_with_discounts,
      cast(shipping as FLOAT64) as shipping,
      quantity,
      cast(tax as FLOAT64) as total_tax_set,
      cast(cogs as FLOAT64) as cogs,
      cast(refunds as FLOAT64) as total_refunds,
      coupons_used,
      cast(total_discounts as FLOAT64) as sub_total_discounts,
      free_shipping_order,
      coalesce(lower(source),"(not set)") as source,
      coalesce(lower(medium),"(not set)") as medium,
      coalesce(lower(campaign),"(not set)") as campaign,
      channel,
      coalesce(lower(device),"(not set)") as device,
      coalesce(lower(landing_page),"(not set)") as landing_page,
      skus_bought,
      products_bought
      from {{ ref('int_hist_transactions__orders') }}
)
select
    order_id,
    u.email,
    order_status,
    date(order_date) as order_date,
    order_source,
    payment_status,
    payment_method_type,
    sub_total_without_discounts,
    sub_total_with_discounts,
    shipping,
    sub_total_with_discounts + shipping as total_value_ex_tax,
    quantity,
    total_tax_set as tax,
    cogs,
    total_refunds,
    coupons_used,
    case
        when coupons_used is null then "No Coupon Order"
        else "Coupon Order"
    END as coupon_order,
    sub_total_discounts as total_discounts,
    free_shipping_order,
    u.source,
    u.medium,
    concat(u.source," / ",u.medium) as source_medium,
    u.campaign,
    case
        when lower(order_source) = "shopify_draft_order" or (contains_substr(email,'customer.service@')) then "Store Order"
        when order_source = "external" then "(Unavailable/Not Set)"
        else attr.channel 
    end as channel,
    device,
    u.landing_page,
    -- This regex_replace is to deal with pages that occur within Shopify's sandboxed environment that has affected site tags.
    REGEXP_REPLACE(
  REGEXP_REPLACE(
    u.landing_page,
    r'/web-pixels@[^/]+/custom/web-pixel-[^/]+/sandbox/[^/]+',
    ''
  ),
  r'\?.*$',
  ''
) AS landing_page_cleaned,
-- This regex_replace is to further clean landing pages to be able to compare to last year, which generally have the same url slugs.

    coalesce(regexp_extract(
        regexp_replace(
            regexp_replace(u.landing_page, r'/web-pixels@[^/]+/custom/web-pixel-[^/]+/sandbox/[^/]+', ''),
            r'\?.*$', ''
        ),
        r'/([^/?]+)/?$'
    ),'(not set)') as landing_page_slug,
    skus_bought,
    products_bought,
    email_marketing_consent as email_status,
    email_marketing_consent_timestamp_est as email_marketing_consent_timestamp,
    datetime_unsubscribed_est as datetime_unsubscribed,
    method_unsubscribed,
    datetime_subscribed_est as datetime_subscribed,
    method_subscribed,
    CASE
    When sub_total_with_discounts + shipping BETWEEN 0.01 AND 50 THEN '1- $0-50'
	WHEN sub_total_with_discounts + shipping BETWEEN 50 AND 100 THEN '2- $50-100'
	WHEN sub_total_with_discounts + shipping BETWEEN 100 AND 150 THEN '3- $100-150'
	WHEN sub_total_with_discounts + shipping BETWEEN 150 AND 200 THEN '4- $150-200'
	when sub_total_with_discounts + shipping > 200 THEN '5- > $200' 
    ELSE 'NA'
    END as aov_cohort,
from cte_union u
-- Adding Klaviyo subscription status. 
left join {{ ref('int_klaviyo__profile_summaries_distinct') }} k
    on k.email = u.email
-- Adding attribution data based on source, medium, campaign, and landing page.
left join {{ ref('int_reference__traffic_attribution_unioned_w_channel') }} attr
    on attr.source = u.source and attr.medium = u.medium and attr.campaign = u.campaign and attr.landing_page = u.landing_page