with

spine as (
    {{ dbt_utils.date_spine(
        datepart="day",
        start_date="cast('" ~ var('date_spine_start') ~ "' as date)",
        end_date="cast('" ~ var('date_spine_end') ~ "' as date)"
    ) }}
),

days as (
    select date_day::date as date_day from spine
),

calendar as (
    select
        int(date_format(date_day, 'yyyyMMdd'))                    as date_key,
        date_day,
        year(date_day)                                              as year,
        quarter(date_day)                                           as quarter,
        month(date_day)                                             as month,
        date_format(date_day, 'MMMM')                                   as month_name,
        dayofmonth(date_day)                                        as day_of_month,
        (weekday(date_day) + 1)                                      as day_of_week,
        dayname(date_day)                                           as day_name,
        (weekday(date_day) + 1) in (6, 7)                            as is_weekend,
        -- independent of the session's WEEK_START parameter
        dateadd(day, 1 - (weekday(date_day) + 1), date_day)          as week_start_date,
        if(
            month(date_day) >= 7,
            year(date_day) || '-' || (year(date_day) + 1),
            (year(date_day) - 1) || '-' || year(date_day)
        )          as academic_year
    from days
),

unknown_member as (
    select
        {{ var('unknown_key') }}    as date_key,
        null::date                  as date_day,
        null::integer               as year,
        null::integer               as quarter,
        null::integer               as month,
        'Unknown'                   as month_name,
        null::integer               as day_of_month,
        null::integer               as day_of_week,
        'Unknown'                   as day_name,
        null::boolean               as is_weekend,
        null::date                  as week_start_date,
        'Unknown'                   as academic_year
),

final as (
    select * from calendar
    union all
    select * from unknown_member
)

select * from final
