select
    *
from {{ source('ga4_orders', 'orders_attribution') }}