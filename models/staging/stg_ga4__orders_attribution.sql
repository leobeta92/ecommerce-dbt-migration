select
    *
from {{ source('transactions', 'orders_attribution') }}