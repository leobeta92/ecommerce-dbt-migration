-- Final order records table that is used in self-service BI dashboard (Looker/Data Studio). Most of the logic is accomplished in the "int_orders_unioned" model, so this just adds a few more that are unique to this 
select
    *,
    case
        when quantity = 1 then 1
        else 0
    END as standalone_order,
    case
        when email_status = "SUBSCRIBED" and date_diff(date(order_date),date(datetime_subscribed),DAY) > 0 then "Already Subscribed at Order Date (Still Subscribed)"

        when email_status = "SUBSCRIBED" and date_diff(date(order_date),date(datetime_subscribed),DAY) < 0 then "Not Yet Subscribed at Order Date (Still Subscribed)"

        when email_status = "SUBSCRIBED" and date_diff(date(order_date),date(datetime_subscribed),DAY) = 0 then "Subscribed at Order Date (Still Subscribed)"

        when email_status = "NEVER_SUBSCRIBED" THEN "Never Subscribed"
        when email_status = "UNSUBSCRIBED" and 
        date_diff(date(order_date),date(datetime_unsubscribed),DAY) > 0 then "Already Unsubscribed at Order Date"
        when email_status = "UNSUBSCRIBED" and 
        date_diff(date(order_date),date(datetime_unsubscribed),DAY) < 0 then "Had Not Unsubscribed at Order Date"
        when date_diff(date(order_date),date(datetime_unsubscribed),DAY) = 0 then "Unsubscribed at Order Date"
        else "Unknown status"
    END as email_status_at_order_date
from {{ ref('int_orders_unioned') }}