-- This staging model pulls in data of GA4 events. Note: this is not pulling from GA4's partitioned tables, but from a separate, static table that incrementally adds events. 

select
    *,
    parse_date('%Y%m%d', _TABLE_SUFFIX) as partition_date
from {{ source('ga4_raw', 'events') }}
where _TABLE_SUFFIX not like 'intraday%'