# Manual steps (owner)

## 1. Databricks login (blocking)
1. If you have no workspace yet, sign up for **Databricks Free Edition** at
   <https://www.databricks.com/learn/free-edition>. Choose Free Edition, not the cloud trial.
2. Open the workspace and copy the address up to `.com`.
3. In a terminal, run `databricks auth login --host <workspace-url>`, accept the profile name
   `DEFAULT`, and approve the login in the browser.
4. Check it: `databricks current-user me`

## 2. GitHub repository (blocks pushing only)
`origin` points to `ankur715/university-dp-databricks`, which does not exist yet or is not visible
to the logged-in account. Create it empty (no README) at <https://github.com/new>.

## 3. Read-only Neon role (recommended)
Run the "Consumer access" SQL in `shared/SOURCE_CONTRACT.md` in the Neon SQL editor, then put that
role's connection string in `.env` as `NEON_DATABASE_URL`. Never commit it.
