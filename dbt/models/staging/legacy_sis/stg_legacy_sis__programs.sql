with

source as (
    select * from {{ source('legacy_sis', 'programs') }}
),

latest as (
    select *
    from source
    qualify row_number() over (
        partition by program_id
        order by timestamp(updated_at) desc, _ingested_at desc
    ) = 1
),

final as (
    select
        int(program_id)           as program_id,
        upper(trim(program_code))           as program_code,
        trim(program_name)                  as program_name,
        upper(trim(degree_level))           as degree_level,
        int(department_id)        as department_id,
        upper(trim(is_active)) = 'Y'        as is_active,
        timestamp(updated_at)     as updated_at,
        _ingested_at
    from latest
)

select * from final
