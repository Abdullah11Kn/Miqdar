"""Checks the scale-link rules against the real Supabase project (ticket #46).

    .venv/bin/python supabase/check_access.py

Needs the simulated scale's login in .env (supabase/register_scale.py mac-sim ...) and the Supabase
CLI logged in (to delete the test phones afterwards). Two anonymous phones, A and B, and the scale:
codes, claims, takeover, Realtime channel joins and messages, and photo access. Exits 1 on a failure.
"""
from __future__ import annotations

import asyncio
import json
import os
import sys
import uuid
from pathlib import Path

import websockets

sys.path.insert(0, str(Path(__file__).resolve().parent))
import supa  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
BUCKET = "scale-photos"
failures: list[str] = []


def load_env() -> None:
    for line in (ROOT / ".env").read_text().splitlines():
        if "=" in line and not line.lstrip().startswith("#"):
            k, v = line.split("=", 1)
            os.environ.setdefault(k.strip(), v.strip().strip('"').strip("'"))


def check(ok: bool, what: str) -> None:
    print(("  ok    " if ok else "  FAIL  ") + what)
    if not ok:
        failures.append(what)


def refused(fn) -> bool:
    try:
        fn()
    except supa.SupabaseError:
        return True
    return False


async def join(key: str, token: str, topic: str) -> tuple[bool, object]:
    """Joins a private channel. Returns (joined, websocket or the error reply)."""
    url = supa.project_url().replace("https://", "wss://") + f"/realtime/v1/websocket?apikey={key}&vsn=1.0.0"
    ws = await websockets.connect(url)
    await ws.send(json.dumps({
        "topic": f"realtime:{topic}", "event": "phx_join", "ref": "1", "join_ref": "1",
        "payload": {"config": {"broadcast": {"self": False, "ack": True}, "presence": {"key": ""},
                               "private": True}, "access_token": token},
    }))
    while True:
        msg = json.loads(await asyncio.wait_for(ws.recv(), 10))
        if msg.get("event") == "phx_reply" and msg.get("ref") == "1":
            if msg["payload"].get("status") == "ok":
                return True, ws
            await ws.close()
            return False, msg["payload"]
        if msg.get("event") in ("system", "phx_error") and msg["payload"].get("status") == "error":
            await ws.close()
            return False, msg["payload"]


async def realtime_checks(key: str, scale_tok: str, a_tok: str, b_tok: str, topic: str) -> None:
    ok_a, ws_a = await join(key, a_tok, topic)
    check(ok_a, "phone A (holder) joins the scale's channel" + ("" if ok_a else f" ({str(ws_a)[:120]})"))
    ok_s, ws_s = await join(key, scale_tok, topic)
    check(ok_s, "the scale joins its own channel")
    ok_b, reply_b = await join(key, b_tok, topic)
    check(not ok_b, f"phone B (not holder) is refused the channel ({str(reply_b)[:80]})")
    if ok_a and ok_s:
        nonce = uuid.uuid4().hex
        await ws_a.send(json.dumps({  # type: ignore[union-attr]
            "topic": f"realtime:{topic}", "event": "broadcast", "ref": "2", "join_ref": "1",
            "payload": {"type": "broadcast", "event": "request", "payload": {"nonce": nonce}},
        }))
        got = False
        try:
            while not got:
                msg = json.loads(await asyncio.wait_for(ws_s.recv(), 10))  # type: ignore[union-attr]
                got = msg.get("event") == "broadcast" and msg["payload"].get("payload", {}).get("nonce") == nonce
        except asyncio.TimeoutError:
            pass
        check(got, "a message from phone A reaches the scale")
    for ws in (ws_a, ws_s):
        if ok_a or ok_s:
            try:
                await ws.close()  # type: ignore[union-attr]
            except Exception:
                pass


def main() -> int:
    load_env()
    key = os.environ["SUPABASE_PUBLISHABLE_KEY"]
    scale_id = os.environ["MIQDAR_SCALE_ID"]
    scale = supa.sign_in_with_password(key, os.environ["MIQDAR_SCALE_EMAIL"], os.environ["MIQDAR_SCALE_PASSWORD"])
    s_tok = scale["access_token"]
    a = supa.sign_in_anonymously(key)
    b = supa.sign_in_anonymously(key)
    a_tok, b_tok = a["access_token"], b["access_token"]
    test_users = [a["user"]["id"], b["user"]["id"]]
    uploaded: list[str] = []
    print(f"Scale {scale_id}; phones A and B signed in anonymously.")
    try:
        check(refused(lambda: supa.rpc(key, a_tok, "scale_new_pair_code", {"p_scale_id": scale_id})),
              "a phone cannot make a pairing code")
        code = supa.rpc(key, s_tok, "scale_new_pair_code", {"p_scale_id": scale_id})[0]["code"]  # type: ignore[index]
        check(refused(lambda: supa.rpc(key, b_tok, "scale_claim", {"p_scale_id": scale_id, "p_code": "0000000000"})),
              "a wrong code is refused")
        check(refused(lambda: supa.request("GET", "/rest/v1/scales?select=*", apikey=key, token=a_tok)),
              "a phone cannot read the scales table (codes stay secret)")
        claim_a = supa.rpc(key, a_tok, "scale_claim", {"p_scale_id": scale_id, "p_code": code})[0]  # type: ignore[index]
        session_a = claim_a["session"]
        check(bool(session_a), "phone A claims the scale with the QR code")
        check(refused(lambda: supa.rpc(key, b_tok, "scale_claim", {"p_scale_id": scale_id, "p_code": code})),
              "the same code cannot be used twice")
        current = supa.rpc(key, s_tok, "scale_current_claim", {"p_scale_id": scale_id})
        check(bool(current) and current[0]["session"] == session_a, "the scale sees phone A's session")  # type: ignore[index]
        check(supa.rpc(key, b_tok, "scale_current_claim", {"p_scale_id": scale_id}) == [],
              "a phone cannot see who holds the scale")
        check(supa.rpc(key, a_tok, "scale_my_claim")[0]["session"] == session_a, "phone A finds its claim again")  # type: ignore[index]

        topic_a = f"scale:{scale_id}:{session_a}"
        asyncio.run(realtime_checks(key, s_tok, a_tok, b_tok, topic_a))

        photo = f"{scale_id}/{session_a}/check-{uuid.uuid4().hex[:8]}.jpg"
        jpeg = b"\xff\xd8\xff\xe0" + b"0" * 64 + b"\xff\xd9"
        # No caching: otherwise a phone that loses the scale could re-download for an hour.
        supa.request("POST", f"/storage/v1/object/{BUCKET}/{photo}", apikey=key, token=s_tok,
                     data=jpeg, content_type="image/jpeg", headers={"cache-control": "no-store"})
        uploaded.append(photo)
        check(supa.request("GET", f"/storage/v1/object/authenticated/{BUCKET}/{photo}", apikey=key, token=a_tok) == jpeg,
              "phone A downloads the scale's photo")
        check(refused(lambda: supa.request("GET", f"/storage/v1/object/authenticated/{BUCKET}/{photo}", apikey=key, token=b_tok)),
              "phone B cannot download it")
        check(refused(lambda: supa.request("POST", f"/storage/v1/object/{BUCKET}/{scale_id}/{session_a}/phone.jpg",
                                           apikey=key, token=a_tok, data=jpeg, content_type="image/jpeg")),
              "a phone cannot upload into the scale's photos")

        print("Takeover: phone B scans a new code.")
        code2 = supa.rpc(key, s_tok, "scale_new_pair_code", {"p_scale_id": scale_id})[0]["code"]  # type: ignore[index]
        session_b = supa.rpc(key, b_tok, "scale_claim", {"p_scale_id": scale_id, "p_code": code2})[0]["session"]  # type: ignore[index]
        check(session_b != session_a, "phone B's claim gets a new session")
        check(supa.rpc(key, a_tok, "scale_my_claim") == [], "phone A no longer holds a scale")
        check(refused(lambda: supa.request("GET", f"/storage/v1/object/authenticated/{BUCKET}/{photo}", apikey=key, token=a_tok)),
              "phone A can no longer download the old photo")

        async def after_takeover() -> None:
            ok_old, _ = await join(key, a_tok, topic_a)
            check(not ok_old, "phone A is refused its old channel")
            ok_new_a, _ = await join(key, a_tok, f"scale:{scale_id}:{session_b}")
            check(not ok_new_a, "phone A is refused phone B's channel")
            ok_new_b, ws = await join(key, b_tok, f"scale:{scale_id}:{session_b}")
            check(ok_new_b, "phone B joins the new channel")
            if ok_new_b:
                await ws.close()  # type: ignore[union-attr]
        asyncio.run(after_takeover())

        check(refused(lambda: supa.rpc(key, a_tok, "scale_release", {"p_scale_id": scale_id})) or
              supa.rpc(key, b_tok, "scale_my_claim") != [], "phone A cannot release phone B's claim")
        supa.rpc(key, b_tok, "scale_release", {"p_scale_id": scale_id})
        check(supa.rpc(key, s_tok, "scale_current_claim", {"p_scale_id": scale_id}) == [], "phone B releases the scale")
    finally:
        for path in uploaded:
            try:
                supa.request("DELETE", f"/storage/v1/object/{BUCKET}/{path}", apikey=key, token=s_tok)
            except supa.SupabaseError as err:
                print(f"  (could not delete test photo {path}: {err})")
        admin = supa.admin_key()
        for uid in test_users:
            supa.request("DELETE", f"/auth/v1/admin/users/{uid}", apikey=admin)
        print("Test phones and photos deleted.")
    print(f"\n{'All checks passed.' if not failures else f'{len(failures)} check(s) failed.'}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
