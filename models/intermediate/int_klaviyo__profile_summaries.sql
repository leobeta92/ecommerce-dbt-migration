-- Adding some logic to this model to standardize timestamps and add subscribed status. Note: an email may have more than one profile. So, to use this as a reference, we need to make a view of unique emails. That will come downstream.
select
  email,
  lower(email) as email_lower,
  first_name,
  last_name,
  phone_number,
  location_address1 as address1,
  location_address2 as address2,
  location_city as city,
  location_country as country,
  location_latitude as latitude,
  location_longitude as longitude,
  location_region as region,
  location_timezone as timezone,
  location_zip as zip,
  email_marketing_consent,
  DATETIME(CAST(email_marketing_consent_timestamp AS TIMESTAMP), 'America/New_York') as email_marketing_consent_timestamp_est,
  case
    when email_marketing_consent = 'UNSUBSCRIBED' then DATETIME(CAST(email_marketing_consent_timestamp AS TIMESTAMP), 'America/New_York')
    else null
  end as datetime_unsubscribed_est,
  case
    when email_marketing_consent = 'UNSUBSCRIBED' then email_marketing_consent_method
    else null
  end as method_unsubscribed,
  case
    when email_marketing_consent = 'SUBSCRIBED' then DATETIME(CAST(email_marketing_consent_timestamp AS TIMESTAMP), 'America/New_York') 
    else null
  end as datetime_subscribed_est,
  case
    when email_marketing_consent = 'SUBSCRIBED' then email_marketing_consent_method
    else null
  end as method_subscribed,
from {{ ref('int_klaviyo__profiles') }}