with

source as (
    select * from {{ source('legacy_sis', 'sections') }}
),

latest as (
    select *
    from source
    qualify row_number() over (
        partition by section_id
        order by timestamp(updated_at) desc, _ingested_at desc
    ) = 1
),

final as (
    select
        int(section_id)                           as section_id,
        int(course_id)                            as course_id,
        upper(trim(term_id))                                as term_id,
        lpad(trim(section_number), 3, '0')                  as section_number,
        int(primary_instructor_id)                as primary_instructor_id,
        -- 'In-Person', 'in person', 'INPERSON', 'online', 'Hybrid' ...
        case regexp_replace(upper(trim(modality)), '[^A-Z]', '')
            when 'INPERSON' then 'IN_PERSON'
            when 'ONLINE' then 'ONLINE'
            when 'HYBRID' then 'HYBRID'
            else 'UNKNOWN'
        end                                                 as modality,
        int(capacity)                             as capacity,
        timestamp(updated_at)                     as updated_at,
        _ingested_at
    from latest
)

select * from final
