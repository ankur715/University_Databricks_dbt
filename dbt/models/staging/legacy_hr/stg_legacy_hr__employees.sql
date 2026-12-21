with

source as (
    select * from {{ source('legacy_hr', 'employees') }}
),

latest as (
    select *
    from source
    qualify row_number() over (
        partition by employee_id
        order by timestamp(updated_at) desc, _ingested_at desc
    ) = 1
),

final as (
    select
        int(employee_id)                      as employee_id,
        upper(trim(employee_number))                    as employee_number,
        initcap(trim(first_name))                       as first_name,
        initcap(trim(last_name))                        as last_name,
        nullif(lower(trim(email)), '')                  as email,
        date(hire_date)                          as hire_date,
        date(termination_date)                   as termination_date,
        -- known legacy defect: a few termination dates precede the hire date
        coalesce(date(termination_date) < date(hire_date), false) as has_invalid_termination,
        int(department_id)                    as department_id,
        int(position_id)                      as position_id,
        case upper(trim(employment_type))
            when 'FT' then 'FT'
            when 'PT' then 'PT'
            when 'ADJUNCT' then 'ADJUNCT'
            else 'UNKNOWN'
        end                                             as employment_type,
        cast(annual_salary as decimal(12, 2))            as annual_salary,      -- PII: staging only, not in marts
        timestamp(updated_at)                 as updated_at,
        _ingested_at
    from latest
)

select * from final
