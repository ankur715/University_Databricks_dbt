# Manual steps (owner)

## 1. Databricks login (done 2026-12-21)
1. If you have no workspace yet, sign up for **Databricks Free Edition** at
   <https://www.databricks.com/learn/free-edition>. Choose Free Edition, not the cloud trial.
2. Open the workspace and copy the address up to `.com`.
3. In a terminal, run `databricks auth login --host <workspace-url>`, accept the profile name
   `DEFAULT`, and approve the login in the browser.
4. Check it: `databricks current-user me`

## 2. GitHub repository (done 2026-12-21)
`origin` is <https://github.com/ankur715/University_Databricks_dbt>.

## 3. Neon password (done 2026-12-21)
The read-only role `sibling_reader` exists with the grants from `shared/SOURCE_CONTRACT.md`.
Run `scripts/set_neon_secret.py` with the path of an env file that holds the owner's
`NEON_DATABASE_URL`. It sets a random password, tests the login and stores the connection string in
the `northfield` secret scope. Nothing secret is printed. It needs the `psycopg` package.

## 4. GitHub Actions secrets (blocks CI/CD only)
In Databricks, open Settings, then Developer, then Access tokens, and create a token. In the GitHub repository, open Settings,
then Secrets and variables, then Actions, and add `DATABRICKS_HOST` (the workspace URL) and `DATABRICKS_TOKEN`.
