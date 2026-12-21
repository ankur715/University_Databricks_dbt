"""Give the read-only Neon role a new random password and store its URL as a Databricks secret.

Run by the owner. The password is never printed or written to disk. Rerun it to rotate the password.
Needs `sibling_reader` to exist, a logged-in Databricks CLI, and NEON_DATABASE_URL (the owner's
connection string) in the environment or in the file given as the first argument.
"""
from __future__ import annotations

import os
import secrets
import subprocess
import sys
from pathlib import Path
from urllib.parse import urlsplit

import psycopg
from psycopg import sql

ROLE = "sibling_reader"
SCOPE, KEY = "northfield", "neon_url"


def owner_url() -> str:
    """Read the owner's connection string from the environment or an env file."""
    if len(sys.argv) > 1:
        for line in Path(sys.argv[1]).read_text().splitlines():
            if line.startswith("NEON_DATABASE_URL="):
                return line.split("=", 1)[1].strip().strip("\"'")
    return os.environ["NEON_DATABASE_URL"]


def main() -> None:
    owner = owner_url()
    parts = urlsplit(owner)
    password = secrets.token_urlsafe(32)
    with psycopg.connect(owner, connect_timeout=20) as conn:
        conn.execute(sql.SQL("alter role {} password {}").format(
            sql.Identifier(ROLE), sql.Literal(password)))
    reader = f"postgresql://{ROLE}:{password}@{parts.hostname}:{parts.port or 5432}{parts.path}"
    with psycopg.connect(reader, sslmode="require", connect_timeout=20) as conn:
        students = conn.execute("select count(*) from legacy_sis.students").fetchone()[0]
    print(f"Signed in as {ROLE}: {students} students readable")
    subprocess.run(["databricks", "secrets", "put-secret", SCOPE, KEY],
                   input=reader, text=True, check=True)
    print(f"Stored the connection string as secret {SCOPE}/{KEY}")


if __name__ == "__main__":
    main()
