-- Configuring some fields to align with metric definitions that can be used by stakeholders from marketing and inventory team. Will be unioned to Shopify orders.

with cte_shopify as (
    SELECT
      REGEXP_EXTRACT(order_id, r'/(\d+)$') AS order_id,
        case
        when cancel_reason is not null then concat("Cancelled: ",cancel_reason)
        when lower(payment_status) in ("partially_refunded") then "Partially Refunded"
        when lower(payment_status) = "refunded" then "Refunded"
        when lower(payment_status) = "paid" and lower(fulfillment_status) = "fulfilled" then "Fulfilled"
        when lower(payment_status) = "paid" and lower(fulfillment_status) = "unfulfilled" and lower(fully_paid) = "true" then "Awaiting Fulfillment"
        else "Other Processing"
      end as order_status,
      order_date AS order_date,
      order_source AS order_source,
      lower(email) as email,
      payment_status,
      payment_method_type,
    sub_total,
    total_shipping_price_set as shipping_without_discount,
    total_shipping_price_set - shipping_discount as shipping_with_discount,
    coupons_used,
    quantity,
    total_tax_set,
    total_refunded_set as total_refunds,
    total_shipping_refunded as shipping_refunds,
    total_refunded_set - (total_tax_set - current_tax) - total_shipping_refunded as sub_total_refunds,
    total_tax_set - current_tax as tax_refunds,
    discounts_code_amount_off as total_discounts,
    shipping_discount,
    case
        when total_shipping_price_set -  shipping_discount = 0 then 1
        else 0
    end as free_shipping_order,
    from {{ ref('stg_shopify__orders') }}
    -- This ensures all orders from previous e-commerce platform are excluded.
    where starts_with(order_name, '1111') = false
),
  cte_ga4 AS (
    SELECT
      order_id,
      source,
      medium,
      campaign,
      channel_group,
      device,
      landing_page
    FROM bigquery.transactions.orders_attribution
  )
select
  s.order_id,
  s.order_status,
  s.order_date,
  s.order_source,
  s.email,
  s.payment_status,
  s.payment_method_type,
-- Modify the sub_total on the downstream table.
  s.sub_total,
  s.shipping_without_discount,
  s.shipping_with_discount,
  s.quantity,
  s.total_tax_set,
  s.total_refunds,
  s.shipping_refunds,
  s.sub_total_refunds,
  s.tax_refunds,
  s.total_discounts,
  s.total_discounts - s.shipping_discount - p.free_gift_discount as sub_total_discount,
  s.shipping_discount,
  p.free_gift_discount,
  p.cogs,
  p.products_bought,
  p.skus_bought,
  s.coupons_used,
  s.free_shipping_order,
  g.source,
  g.medium,
  g.campaign,
  case
    when s.order_source = "shopify_draft_order" then "Store Order"
    when (contains_substr(email,'customer.service@')  then "Store Order"
    when g.channel_group is null then "(Unavailable/Not Set)"
    else g.channel_group
  END as channel,
  g.device,
  g.landing_page
from cte_shopify s
left join cte_ga4 g
  on g.order_id = s.order_id
--   This join adds the cost of goods sold, which needs to be calculated from the line items dataset.
left join {{ ref('int_shopify__orders_product_cogs') }} p
  on p.order_id = s.order_id
