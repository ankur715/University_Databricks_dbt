# Security

Three Databricks account groups stand in for Active Directory groups. Rules are in `sql/04_security.sql`.

| Group | Rows in `dim_student` | Email and birth date | Other gold tables |
|---|---|---|---|
| `nf_reporter` | All | Masked | All |
| `nf_engineering` | Students in School of Engineering programs | Masked | Four dimensions, no facts |
| `nf_pii_reader` | No access by itself; add it to a reader | Clear | none |

Bronze, silver, `ops` and the dbt schemas have no grants, so only the owner can read them. Bronze holds unmasked source
data, including salaries. Salary is dropped in silver.

## How it was checked (2026-12-21)
The owner's account was put in each group in turn, `dim_student` was queried, and the membership was removed again.

| Member of | Rows | Clear emails | Full birth dates | Departments |
|---|---:|---:|---:|---:|
| none of the groups | 2,001 | 0 | 0 | 16 |
| `nf_pii_reader` | 2,001 | 1,951 | 1,919 | 16 |
| `nf_engineering` | 352 | 0 | 0 | 3 |

Rows include the unknown member. The masks were still in place after a full pipeline run. The grants themselves were not
tested, because that needs a second user.

## Things to know
- Membership changes reach queries late: about a minute at best, and one removal took more than 5 minutes. Until then,
  `ops.gold_checks` can report a missing unknown member, because the row filter hides it. Check with
  `select is_account_group_member('nf_engineering')` before running anything.
- The filter only limits `nf_engineering`; any other group with SELECT sees every row. Grant new groups with care.
- **Never add the pipeline's owner to `nf_engineering`.** The pipeline would read a filtered `dim_student` and lose student keys.

## Creating the groups
```bash
databricks api post /api/2.0/account/scim/v2/Groups --json '{"displayName":"nf_reporter","schemas":["urn:ietf:params:scim:schemas:core:2.0:Group"]}'
```
Repeat for the other two. `databricks groups create` makes workspace-only groups, which Unity Catalog grants do not accept.

## On Azure Databricks
Entra ID groups would be synced to the account by SCIM under the same names, so the grants, masks and filter would not change.
