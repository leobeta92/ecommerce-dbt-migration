-- This creates a unique table of emails. 
  
  select
  email_lower as email,
  first_name as klaviyo_first_name,
  last_name as klaviyo_last_name,
  phone_number as klaviyo_phone_number,
  address1 as klaviyo_address1,
  address2 as klaviyo_address2,
  city as klaviyo_city,
  country as klaviyo_country,
  region as klaviyo_region,
  zip as klaviyo_zip,
  email_marketing_consent,
  email_marketing_consent_timestamp_est,
  datetime_unsubscribed_est,
  method_unsubscribed, 
  datetime_subscribed_est, 
  method_subscribed,
  count(email_lower)
    over (
      partition by email_lower
      order by city desc
    ) as times,
    row_number()
      over (
        partition by email_lower
        order by first_name desc
      ) as row_num
from {{ ref('int_klaviyo__profile_summaries') }} 
where email_lower is not null
group by all
qualify row_num = 1