# Manual steps (owner)

## 1. Databricks login (done 2026-12-21)
1. If you have no workspace yet, sign up for **Databricks Free Edition** at
   <https://www.databricks.com/learn/free-edition>. Choose Free Edition, not the cloud trial.
2. Open the workspace and copy the address up to `.com`.
3. In a terminal, run `databricks auth login --host <workspace-url>`, accept the profile name
   `DEFAULT`, and approve the login in the browser.
4. Check it: `databricks current-user me`

## 2. GitHub repository (blocks pushing only)
`origin` points to `ankur715/university-dp-databricks`, which does not exist yet or is not visible
to the logged-in account. Create it empty (no README) at <https://github.com/new>.

## 3. Read-only Neon role and secret (blocks ingestion)
1. In the Neon SQL editor, run the "Consumer access" SQL from `shared/SOURCE_CONTRACT.md` with a
   password you generate. This creates `sibling_reader`, which can only read.
2. Copy your Neon connection string and replace its user and password with that role's:
   `postgresql://sibling_reader:<password>@<host>/neondb`
3. Run `databricks secrets put-secret northfield neon_url` and paste the string at the prompt.
   Never commit it or paste it into chat.
4. Check that the name is listed: `databricks secrets list-secrets northfield`
