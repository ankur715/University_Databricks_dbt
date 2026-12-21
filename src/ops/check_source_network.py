# Databricks notebook source
"""Check whether serverless compute can reach the Postgres source. Sends no credentials."""
import json
import socket
import struct

dbutils.widgets.text("host", "")  # noqa: F821
dbutils.widgets.text("port", "5432")  # noqa: F821


def probe(host: str, port: int, timeout: float = 15.0) -> dict[str, str]:
    """Resolve the host, open a TCP connection and send a Postgres SSLRequest."""
    result: dict[str, str] = {}
    try:
        socket.getaddrinfo(host, port)
        result["dns"] = "ok"
        with socket.create_connection((host, port), timeout=timeout) as conn:
            result["tcp"] = "ok"
            conn.sendall(struct.pack("!ii", 8, 80877103))
            result["postgres_ssl"] = "ok" if conn.recv(1) == b"S" else "unexpected reply"
    except OSError as exc:
        result["error"] = f"{type(exc).__name__}: {exc.strerror or 'timed out or refused'}"
    return result


target = probe(dbutils.widgets.get("host"), int(dbutils.widgets.get("port")))  # noqa: F821
control = probe("pypi.org", 443)
dbutils.notebook.exit(json.dumps({"source": target, "control_pypi": control}))  # noqa: F821
