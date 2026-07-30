-- Sourcing different tables with discounts. BigCommerce changed their discount schema, so any discounts after end of 2024 are in a new table that I have to pull from. My solution/workaround was to create an intermediary table that standardizes the source tables and then work off of that, instead of repeating all of that logic here.

create or replace table `transactions.orders_and_products_coupons_reference` as

-- This CTE brings together 3 different tables: a BigCommerce product line-level discounts table, a BigCommerce order-level discounts table, and a BigCommerce order table. The final table is a record of all the discounts and codes associated with an order. It identifies the type of discount, as well (i.e. if it was a code-based monetary discount or if discount was applied automatically).
with cte_product_order_discounts as (

-- Discounts Table aggregated from a different table. This table aggregated product line-level discounts (which may or may not have been code-based) and collapsed it into a table with one row per order with the sum of the product discounts for that order.
with cte_product_level_discounts_table as (
  select
  *
  from `transactions.orders_coupons_reference`
),
  
-- Orders Discount table from BigCommerce. Order level discounts were code-based, but an order may have had multiple codes applied. In order to avoid duplication in main orders table, this also had to be collapsed to be one row per order with the sum of the discounts. Note: free shipping did not show up as a monetary discount.
cte_bc_order_discounts as (
with cte_orders_discounts as (
  select
order_id,
  string_agg(
    distinct UPPER(coupon_code)
    order by UPPER(coupon_code)
    ) as order_level_codes_used,
count(*) as orders
from `bigcommerce.bc_order_discounts`
group by order_id
order by orders desc
)
  

select
order_id,
order_level_codes_used,
count(*) as orders
from cte_orders_discounts
group by order_id, order_level_codes_used
order by orders desc
),

--  Orders Table from BigCommerce
cte_bc_orders as (
-- Final CTE select
  select
    order_id as bc_order_order_id,
    shipping_excluding_tax as shipping,
    coupon_code as bc_order_code,
    coupon_discount as bc_order_discount
  from `bigcommerce.bc_order`
)

select
bc_orders.bc_order_order_id as order_id,
bc_orders.bc_order_code as bc_orders_code,
bc_orders.bc_order_discount as bc_orders_order_discount,
case
  when product_level_discounts.discounts_used = "No Discounts" and product_level_discounts.coupons_used = "No Coupon" and bc_order_discounts.order_level_codes_used is not null then concat("Order Level Discount: ",bc_order_discounts.order_level_codes_used)
else product_level_discounts.discounts_used

end as order_total_discounts_used,
bc_order_discounts.order_level_codes_used as bc_order_discounts_order_level_codes_used,
product_level_discounts.coupons_used as product_level_discounts_coupons_used,
product_level_discounts.discounts_used as product_level_discounts_discounts_used,
product_level_discounts.product_names as product_level_discounts_product_names,
product_level_discounts.free_shipping_order as product_level_discounts_free_shipping_order,
coalesce(product_level_discounts.discounts_code_amount_off,0) as product_level_discounts_discounts_code_amount_off,
coalesce(product_level_discounts.discounts_code_gwp,0) as product_level_discounts_discounts_code_gwp,
coalesce(product_level_discounts.discounts_auto_amount_off,0) as product_level_discounts_discounts_auto_amount_off,
coalesce(product_level_discounts.discounts_auto_gwp,0) as product_level_discounts_discounts_auto_gwp,

from cte_bc_orders bc_orders
left join cte_product_level_discounts_table product_level_discounts
on product_level_discounts.order_id = bc_orders.bc_order_order_id
left join cte_bc_order_discounts bc_order_discounts
on bc_order_discounts.order_id = bc_orders.bc_order_order_id
)

-- This is final result. Adding logic identifying code type. Manual process that requires familiarity with business's coupon naming conventions.
select
    *,
    CASE
      WHEN bc_order_discounts_order_level_codes_used IS NULL AND product_level_discounts_coupons_used = "No Coupon" AND bc_orders_code IS NULL AND product_level_discounts_discounts_used = "No Discounts" THEN "No Code or Discount"
      when order_id < 120000000 then "Pre-BC"
      WHEN bc_order_discounts_order_level_codes_used IS NULL
    AND product_level_discounts_coupons_used = "No Coupon"
    AND bc_orders_code IS NULL
    AND product_level_discounts_discounts_used = "MANUAL DISCOUNT" THEN "Customer Service/Pre-BC"
      WHEN bc_order_discounts_order_level_codes_used IS NULL AND product_level_discounts_coupons_used = "No Coupon" AND bc_orders_code IS NULL AND product_level_discounts_discounts_used IS NOT NULL THEN "Automatic Discount"
      WHEN contains_substr(product_level_discounts_coupons_used, "NO COUPON") = TRUE
    AND regexp_contains(product_level_discounts_coupons_used, bc_order_discounts_order_level_codes_used) THEN "Order-Level and Automatic Discount"
    -- AND contains_substr(product_level_discounts_coupons_used, bc_order_discounts_order_level_codes_used) = TRUE THEN "Order-Level and Automatic Discount"
      WHEN product_level_discounts_coupons_used like "%NO COUPON%" 
    AND (bc_order_discounts_order_level_codes_used like product_level_discounts_coupons_used) THEN "Order-Level and Automatic Discount"
      WHEN UPPER(COALESCE(bc_orders_code, "No Coupon")) = UPPER(product_level_discounts_coupons_used) AND UPPER(bc_order_discounts_order_level_codes_used) != UPPER(product_level_discounts_coupons_used) THEN "Order-Level Code"
      WHEN UPPER(bc_order_discounts_order_level_codes_used) = UPPER(product_level_discounts_coupons_used) THEN "Order-Level Code"
      WHEN contains_substr(bc_order_discounts_order_level_codes_used, ",") THEN "Multiple Discounts"
END as discount_type
from cte_product_order_discounts
