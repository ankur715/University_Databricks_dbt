with

source as (
    select * from {{ source('legacy_hr', 'positions') }}
),

latest as (
    select *
    from source
    qualify row_number() over (
        partition by position_id
        order by timestamp(updated_at) desc, _ingested_at desc
    ) = 1
),

final as (
    select
        int(position_id)                      as position_id,
        upper(trim(position_code))                      as position_code,
        trim(position_title)                            as position_title,
        upper(trim(job_family))                         as job_family,
        upper(trim(is_faculty)) = 'Y'                   as is_faculty,
        timestamp(updated_at)                 as updated_at,
        _ingested_at
    from latest
)

select * from final
