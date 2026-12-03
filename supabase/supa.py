"""Small Supabase helpers for the Miqdar scripts, standard library only (they also run on the Pi).

Admin calls need the project's secret key. It is never stored: admin_key() asks the Supabase CLI,
which must be logged in on this Mac (`npx supabase login`).
"""
from __future__ import annotations

import json
import os
import subprocess
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJECT_REF = "cqaepcilcwonruigfnlo"
CLI = ["npx", "--yes", "supabase@3.5.0"]


def project_url() -> str:
    return os.environ.get("SUPABASE_URL") or f"https://{PROJECT_REF}.supabase.co"


def _keys() -> list[dict]:
    out = subprocess.run(
        [*CLI, "projects", "api-keys", "--project-ref", PROJECT_REF, "-o", "json"],
        cwd=ROOT, capture_output=True, text=True, check=True,
    ).stdout
    return json.loads(out[out.index("["):])


def publishable_key() -> str:
    if os.environ.get("SUPABASE_PUBLISHABLE_KEY"):
        return os.environ["SUPABASE_PUBLISHABLE_KEY"]
    return next(k["api_key"] for k in _keys() if k.get("type") == "publishable")


def admin_key() -> str:
    """The legacy service_role key: accepted by every Supabase service as both apikey and bearer."""
    return next(k["api_key"] for k in _keys() if k.get("name") == "service_role")


class SupabaseError(Exception):
    def __init__(self, status: int, body: str):
        super().__init__(f"HTTP {status}: {body[:300]}")
        self.status = status
        self.body = body


def request(method: str, path: str, *, apikey: str, token: str | None = None,
            body: object | None = None, data: bytes | None = None,
            content_type: str = "application/json", timeout: float = 15,
            headers: dict[str, str] | None = None) -> object:
    headers = {"apikey": apikey, "Authorization": f"Bearer {token or apikey}", **(headers or {})}
    if body is not None:
        data = json.dumps(body).encode()
    if data is not None:
        headers["Content-Type"] = content_type
    req = urllib.request.Request(project_url() + path, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read()
    except urllib.error.HTTPError as err:
        raise SupabaseError(err.code, err.read().decode("utf-8", "replace")) from None
    if not raw:
        return None
    try:
        return json.loads(raw)
    except ValueError:
        return raw


def sign_in_anonymously(apikey: str) -> dict:
    return request("POST", "/auth/v1/signup", apikey=apikey, body={})  # type: ignore[return-value]


def sign_in_with_password(apikey: str, email: str, password: str) -> dict:
    return request("POST", "/auth/v1/token?grant_type=password", apikey=apikey,
                   body={"email": email, "password": password})  # type: ignore[return-value]


def rpc(apikey: str, token: str, name: str, args: dict | None = None) -> object:
    return request("POST", f"/rest/v1/rpc/{name}", apikey=apikey, token=token, body=args or {})


def refresh_session(apikey: str, refresh_token: str) -> dict:
    return request("POST", "/auth/v1/token?grant_type=refresh_token", apikey=apikey,
                   body={"refresh_token": refresh_token})  # type: ignore[return-value]
