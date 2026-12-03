"""End-to-end check of the cloud bridge through the real Supabase project (ticket #47).

Needs the simulated scale and the bridge running on this Mac, with the mac-sim login in .env:
    ./start_scale_app.sh --headless --mock
    MIQDAR_BRIDGE_ALLOW_SIMULATION=1 python3 cloud_bridge.py
    .venv/bin/python supabase/check_bridge.py

A pretend phone A links (the pairing code is made with the scale's own login, standing in for the
QR code), watches the live weight, puts 180 g of pretend food on, zeroes, captures, downloads the
photo, then phone B takes over and A must go quiet. It talks to the scale only through Supabase and
prints the delays it measured. Test phones are deleted afterwards. Exits 1 on a failure.
"""
from __future__ import annotations

import asyncio
import json
import os
import statistics
import sys
import time
import uuid
from pathlib import Path

import websockets

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_access  # noqa: E402
import supa  # noqa: E402

failures: list[str] = []


def check(ok: bool, what: str) -> None:
    print(("  ok    " if ok else "  FAIL  ") + what)
    if not ok:
        failures.append(what)


class Phone:
    def __init__(self, key: str, token: str, topic: str) -> None:
        self.key, self.token, self.topic = key, token, topic
        self.ws = None
        self.lives: list[tuple[float, dict]] = []
        self.responses: dict[str, asyncio.Future] = {}
        self.reader = None

    async def open(self) -> bool:
        joined, ws = await check_access.join(self.key, self.token, self.topic)
        if not joined:
            return False
        self.ws = ws
        self.reader = asyncio.create_task(self._read())
        return True

    async def _read(self) -> None:
        async for raw in self.ws:
            msg = json.loads(raw)
            if msg.get("event") != "broadcast":
                continue
            inner = msg["payload"]
            if inner.get("event") == "live":
                self.lives.append((time.monotonic(), inner["payload"]))
            elif inner.get("event") == "response":
                future = self.responses.pop(inner["payload"].get("id"), None)
                if future and not future.done():
                    future.set_result(inner["payload"])

    async def ask(self, method: str, path: str, body: dict | None = None, timeout: float = 60) -> tuple[dict, float]:
        req_id = uuid.uuid4().hex
        future = asyncio.get_running_loop().create_future()
        self.responses[req_id] = future
        started = time.monotonic()
        await self.ws.send(json.dumps({
            "topic": f"realtime:{self.topic}", "event": "broadcast", "ref": req_id[:8], "join_ref": "1",
            "payload": {"type": "broadcast", "event": "request",
                        "payload": {"id": req_id, "method": method, "path": path, "body": body}},
        }))
        answer = await asyncio.wait_for(future, timeout)
        return answer, (time.monotonic() - started) * 1000

    async def wait_live(self, test, seconds: float = 8) -> dict | None:
        end = time.monotonic() + seconds
        while time.monotonic() < end:
            for _, live in reversed(self.lives):
                if live.get("status") == 200 and test(live["body"]):
                    return live["body"]
            await asyncio.sleep(0.1)
        return None

    async def close(self) -> None:
        if self.reader:
            self.reader.cancel()
        if self.ws:
            await self.ws.close()


async def main_async(key: str, scale_id: str, s_tok: str, a_tok: str, b_tok: str) -> None:
    code = supa.rpc(key, s_tok, "scale_new_pair_code", {"p_scale_id": scale_id})[0]["code"]  # type: ignore[index]
    session_a = supa.rpc(key, a_tok, "scale_claim", {"p_scale_id": scale_id, "p_code": code})[0]["session"]  # type: ignore[index]
    claimed_at = time.monotonic()
    phone = Phone(key, a_tok, f"scale:{scale_id}:{session_a}")
    check(await phone.open(), "phone A links and joins its channel")

    first = await phone.wait_live(lambda b: "live_weight_g" in b, seconds=10)
    check(first is not None, "live status arrives through Supabase")
    if first is not None:
        print(f"        first live status {phone.lives[0][0] - claimed_at:.1f} s after linking")
    await asyncio.sleep(3)
    stamps = [t for t, _ in phone.lives[-7:]]
    if len(stamps) > 2:
        gaps = [b - a for a, b in zip(stamps, stamps[1:])]
        print(f"        live status every {statistics.mean(gaps) * 1000:.0f} ms on average")
        check(statistics.mean(gaps) < 0.8, "live status about twice a second")

    answer, ms = await phone.ask("POST", "/scale/simulate", {"weight_g": 180})
    check(answer["status"] == 200, f"pretend food placed (round trip {ms:.0f} ms)")
    seen = await phone.wait_live(lambda b: abs(b.get("live_weight_g", 0) - 180) < 5)
    check(seen is not None, "the live weight shows about 180 g")

    answer, ms = await phone.ask("POST", "/scale/tare", {})
    check(answer["status"] == 200 and answer["body"].get("success") is True, f"Zero works (round trip {ms:.0f} ms)")
    await phone.ask("POST", "/scale/simulate", {"weight_g": 180})
    await phone.wait_live(lambda b: abs(b.get("live_weight_g", 0) - 180) < 5)

    answer, ms = await phone.ask("POST", "/scale/capture", {"save": False}, timeout=90)
    body = answer["body"]
    check(answer["status"] == 200 and "image_path" in body and "image_base64" not in json.dumps(body),
          f"Capture answers with a photo path, not the photo ({ms / 1000:.1f} s round trip)")
    if "image_path" in body:
        started = time.monotonic()
        photo = supa.request("GET", f"/storage/v1/object/authenticated/scale-photos/{body['image_path']}",
                             apikey=key, token=a_tok, timeout=30)
        took = (time.monotonic() - started) * 1000
        check(isinstance(photo, bytes) and photo[:2] == b"\xff\xd8",
              f"phone A downloads the photo ({len(photo) // 1024 if isinstance(photo, bytes) else 0} KB, {took:.0f} ms)")
        check(refused(lambda: supa.request("GET", f"/storage/v1/object/authenticated/scale-photos/{body['image_path']}",
                                           apikey=key, token=b_tok)), "phone B cannot download it")

    answer, _ = await phone.ask("GET", "/scale/capture/latest")
    check(answer["status"] == 200 and "image_path" in answer["body"], "the latest capture comes back with the same path")
    answer, _ = await phone.ask("POST", "/meals", {})
    check(answer["status"] == 403, "a route the app does not use is refused")

    print("Takeover: phone B scans a new code.")
    code2 = supa.rpc(key, s_tok, "scale_new_pair_code", {"p_scale_id": scale_id})[0]["code"]  # type: ignore[index]
    session_b = supa.rpc(key, b_tok, "scale_claim", {"p_scale_id": scale_id, "p_code": code2})[0]["session"]  # type: ignore[index]
    taken = time.monotonic()
    phone_b = Phone(key, b_tok, f"scale:{scale_id}:{session_b}")
    check(await phone_b.open(), "phone B joins the new channel")
    got_b = await phone_b.wait_live(lambda b: "live_weight_g" in b, seconds=10)
    check(got_b is not None, "phone B gets live status")
    if got_b is not None:
        print(f"        phone B's first live status {phone_b.lives[0][0] - taken:.1f} s after taking over")
    await asyncio.sleep(1)
    count = len(phone.lives)
    await asyncio.sleep(3)
    check(len(phone.lives) == count, "phone A gets nothing after the takeover")
    try:
        await phone.ask("POST", "/scale/tare", {}, timeout=5)
        check(False, "phone A's requests are no longer answered")
    except asyncio.TimeoutError:
        check(True, "phone A's requests are no longer answered")

    supa.rpc(key, b_tok, "scale_release", {"p_scale_id": scale_id})
    await asyncio.sleep(3)
    count = len(phone_b.lives)
    await asyncio.sleep(2)
    check(len(phone_b.lives) == count, "after release the bridge goes quiet")
    await phone.close()
    await phone_b.close()


def refused(fn) -> bool:
    try:
        fn()
    except supa.SupabaseError:
        return True
    return False


def main() -> int:
    check_access.load_env()
    key, scale_id = os.environ["SUPABASE_PUBLISHABLE_KEY"], os.environ["MIQDAR_SCALE_ID"]
    s_tok = supa.sign_in_with_password(key, os.environ["MIQDAR_SCALE_EMAIL"], os.environ["MIQDAR_SCALE_PASSWORD"])["access_token"]
    a, b = supa.sign_in_anonymously(key), supa.sign_in_anonymously(key)
    try:
        asyncio.run(main_async(key, scale_id, s_tok, a["access_token"], b["access_token"]))
    finally:
        try:
            supa.rpc(key, s_tok, "scale_release", {"p_scale_id": scale_id})
        except supa.SupabaseError:
            pass
        admin = supa.admin_key()
        for user in (a, b):
            supa.request("DELETE", f"/auth/v1/admin/users/{user['user']['id']}", apikey=admin)
        print("Test phones deleted.")
    print(f"\n{'All checks passed.' if not failures else f'{len(failures)} check(s) failed.'}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
