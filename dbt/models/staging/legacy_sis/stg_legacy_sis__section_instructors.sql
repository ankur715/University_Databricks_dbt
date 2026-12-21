with

source as (
    select * from {{ source('legacy_sis', 'section_instructors') }}
),

latest as (
    select *
    from source
    qualify row_number() over (
        partition by section_id, employee_id
        order by timestamp(updated_at) desc, _ingested_at desc
    ) = 1
),

final as (
    select
        int(section_id)                       as section_id,
        int(employee_id)                      as employee_id,
        upper(trim(instructor_role))                    as instructor_role,
        cast(allocation_pct as decimal(5, 2))            as allocation_pct,
        cast(allocation_pct as decimal(5, 2)) / 100      as allocation_weight,
        timestamp(updated_at)                 as updated_at,
        _ingested_at
    from latest
)

select * from final
