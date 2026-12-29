/*
  Weather reference data (daily, per city).

  Not required by any question, but staging it is cheap and it lets the Q7
  daily revenue report be enriched with weather context, demonstrating source
  composability. Kept strictly LEFT JOIN downstream so weather gaps can never
  drop revenue rows.
*/
with source as (

    select * from {{ ref('raw_weather') }}

)

select
    cast(date as date)                as weather_date,
    trim(cast(city as varchar))       as city,
    cast(temperature as numeric(6,2))  as temperature,
    cast(precipitation as numeric(6,2)) as precipitation
from source
