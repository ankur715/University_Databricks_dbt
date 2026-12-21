with

source as (
    select * from {{ source('legacy_sis', 'courses') }}
),

latest as (
    select *
    from source
    qualify row_number() over (
        partition by course_id
        order by timestamp(updated_at) desc, _ingested_at desc
    ) = 1
),

final as (
    select
        int(course_id)                as course_id,
        upper(trim(subject_code))               as subject_code,
        trim(course_number)                     as course_number,
        trim(course_title)                      as course_title,
        cast(credit_hours as decimal(4, 1))      as credit_hours,
        int(department_id)            as department_id,
        upper(trim(course_level))               as course_level,
        timestamp(updated_at)         as updated_at,
        _ingested_at
    from latest
)

select * from final
