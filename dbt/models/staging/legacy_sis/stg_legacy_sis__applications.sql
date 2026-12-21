with

source as (
    select * from {{ source('legacy_sis', 'applications') }}
),

latest as (
    select *
    from source
    qualify row_number() over (
        partition by application_id
        order by timestamp(updated_at) desc, _ingested_at desc
    ) = 1
),

final as (
    select
        int(application_id)                   as application_id,
        int(program_id)                       as program_id,
        upper(trim(term_id))                            as term_id,
        date(application_date)                   as application_date,
        date(admit_date)                         as admit_date,
        date(deposit_date)                       as deposit_date,
        int(enrolled_student_id)              as enrolled_student_id,
        upper(trim(application_status))                 as application_status,
        -- applicant name/email deliberately not carried forward: not needed for funnel analytics
        timestamp(updated_at)                 as updated_at,
        _ingested_at
    from latest
)

select * from final
