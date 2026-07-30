-- This creates a master table of orders with attribution and discounts information. See other files for how those tables are materialized.

CREATE OR REPLACE TABLE `transactions.orders_table` as

with cte_ga as (

-- Order attribution data can be found in ga4_merge.sql and update_attribution_table.sql
SELECT
* 
FROM `transactions.orders_attribution` as ga
),

-- This takes information from line itms information and is used to calculate COGS (cost of goods sold).
cte_oli as (
    SELECT
    order_id, 
    sum(product_total_cost) as product_total_cost 
    from `bigcommerce.bc_order_line_items`
 group by order_id
),

-- Discounts table information can be found in coupons_reference.sql
cte_discounts as (
  select
  *
  from `transactions.orders_and_products_coupons_reference`
)

SELECT 
orders.order_id as order_id,
orders.order_status as order_status,
orders.order_created_date_time as order_date,
orders.order_source as order_source,
orders.customer_id as customer_id,
orders.payment_status as payment_status,
orders.payment_method_type as payment_method_type,
orders.credit_card_type as credit_card,
orders.gift_certificate_amount_redeemed as gift_certificates,
orders.sub_total_excluding_tax as sub_total,
orders.shipping_excluding_tax as shipping, 
orders.total_items as quantity,
orders.total_tax as tax,
orders.refund_amount as refunds,
coupons.order_total_discounts_used as discounts_used,
coupons.bc_order_discounts_order_level_codes_used as coupons_used,
coupons.discount_type,

-- This adds an extra dimension for analysis. Describes general category of coupon/discount code.
case
  when coupons.discount_type = "No Code or Discount" then "No Coupon/Discount"
  when coupons.discount_type = "Pre-BC" then "Pre-BC (No Code Available)"
  when coupons.discount_type = "Customer Service/Pre-BC" then "Customer Service Code or Discount"
  when coupons.discount_type = "Automatic Discount" then "Automatic Discount"
  when length(coupons.bc_order_discounts_order_level_codes_used) = 8 and (
    starts_with(coupons.order_total_discounts_used,"$10 OFF (") = true
    or starts_with(coupons.order_total_discounts_used,"$15 OFF (") = true
    or starts_with(coupons.order_total_discounts_used,"$20 OFF (") = true
    or starts_with(coupons.order_total_discounts_used,"$25 OFF (") = true
    or starts_with(coupons.order_total_discounts_used,"$30 OFF (") = true
    or starts_with(coupons.order_total_discounts_used,"$5 OFF (") = true
    or starts_with(coupons.order_total_discounts_used,"$5 OFF FOR") = true
    or starts_with(coupons.order_total_discounts_used,"FREE PRODUCT PROMOTION") = true
    or starts_with(coupons.order_total_discounts_used,"$15 BRONZE TIER") = true
  ) THEN "Loyalty Code"
  when coupons.discount_type = "Order-Level and Automatic Discount" then "General Promotion Code & Automatic Discount"
  else "General Promotion Code"
end as coupon_code_type,
coupons.product_level_discounts_discounts_code_amount_off as discounts_code_amount_off,
coupons.product_level_discounts_discounts_code_gwp as discounts_code_gwp,
coupons.product_level_discounts_discounts_auto_amount_off as discounts_auto_amount_off,
coupons.product_level_discounts_discounts_auto_gwp as discounts_auto_gwp,
coupons.product_level_discounts_free_shipping_order as free_shipping_order,
oli.product_total_cost as product_total_cost,
ga.source as source,
ga.medium as medium,
ga.campaign as campaign,
ga.device as device,
-- For orders in BC order table that do not appear in order attribution table. 
coalesce(ga.channel_group,'(Unavailable/Not Set)') as channel,
from `bigcommerce.bc_order` as orders
LEFT JOIN cte_ga as ga
      on ga.order_id = cast(orders.order_id as string)
LEFT JOIN cte_oli oli
  on orders.order_id = oli.order_id
LEFT JOIN cte_discounts coupons
  on coupons.order_id = orders.order_id
;
