"""Thin HTTP client for Cloudflare D1, shaped enough like sqlite3's
Connection/Cursor that planner_repository.py barely has to change when
switching from a local sqlite file to D1.
"""
import httpx

_API_BASE = "https://api.cloudflare.com/client/v4"


class D1Cursor:
    def __init__(self, rows: list[dict], last_row_id: int | None):
        self._rows = rows
        self.lastrowid = last_row_id

    def fetchone(self) -> dict | None:
        return self._rows[0] if self._rows else None

    def fetchall(self) -> list[dict]:
        return self._rows


class D1Connection:
    def __init__(self, account_id: str, api_token: str, database_id: str):
        self._url = f"{_API_BASE}/accounts/{account_id}/d1/database/{database_id}/query"
        self._headers = {"Authorization": f"Bearer {api_token}", "Content-Type": "application/json"}

    def execute(self, sql: str, params: list | tuple = ()) -> D1Cursor:
        resp = httpx.post(
            self._url,
            headers=self._headers,
            json={"sql": sql, "params": list(params)},
            timeout=30,
        )
        resp.raise_for_status()
        body = resp.json()
        if not body.get("success"):
            raise RuntimeError(f"D1 query failed: {body.get('errors')}")
        result = body["result"][0]
        if not result.get("success", True):
            raise RuntimeError(f"D1 query failed: {result.get('error')}")
        rows = result.get("results") or []
        meta = result.get("meta") or {}
        return D1Cursor(rows, meta.get("last_row_id"))

    def executescript(self, sql: str) -> None:
        self.execute(sql)

    def commit(self) -> None:
        pass  # D1 auto-commits every query over HTTP - nothing to flush.
