#!/usr/bin/env python3
"""Miqdar cloud bridge: lets a phone use the scale from any network, through Supabase (issue #45, #47).

Runs beside app.py on the Pi (or beside the simulated scale on a Mac). It signs in as the scale's
own Supabase user and checks every 2 s which phone holds the scale (public.scale_claims). While a
phone holds it, the bridge joins the private Realtime channel scale:<scale_id>:<session> and:
  - passes each "request" from the phone to the local API (127.0.0.1:8080) and broadcasts the
    "response", for the scale routes the app uses only;
  - broadcasts the local /scale/live status as "live" every 500 ms;
  - moves photos out of answers into the private bucket scale-photos/<scale_id>/<session>/, because
    Realtime messages are too small for them, and puts their path in place of the image.
A newer claim has a new session, so the bridge leaves the old channel and the old phone is cut off.
With no phone holding the scale it sends nothing. Photos older than a day are deleted.

Settings come from .env (written by supabase/register_scale.py): SUPABASE_URL,
SUPABASE_PUBLISHABLE_KEY, MIQDAR_SCALE_ID, MIQDAR_SCALE_EMAIL, MIQDAR_SCALE_PASSWORD. Optional:
MIQDAR_API_TOKEN (if the local API needs it), MIQDAR_BRIDGE_ALLOW_SIMULATION=1 (Mac testing only).

    python3 cloud_bridge.py [--port 8080] [--parent-pid PID]

Messages, all Realtime broadcasts on the channel:
  phone -> scale  "request"  {"id": str, "method": "GET"|"POST", "path": str, "body": {...}}
  scale -> phone  "response" {"id": str, "status": int, "body": {...}}
  scale -> phone  "live"     {"status": int, "body": {...}}   (body is /scale/live, or an error)
"""
from __future__ import annotations

import argparse
import asyncio
import base64
import binascii
import hashlib
import itertools
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from collections import OrderedDict
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Awaitable, Callable, Optional, Protocol

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / "supabase"))
import supa  # noqa: E402

BUCKET = "scale-photos"
LIVE_INTERVAL_S = 0.5
CLAIM_POLL_S = 2.0
PHOTO_MAX_AGE = timedelta(days=1)
MAX_MESSAGE_BYTES = 200_000  # Realtime's free plan refuses broadcasts over 256 KB

# The scale routes the app uses. Everything else on the local API (meals, foods, goals) stays local.
ALLOWED_ROUTES = {
    ("GET", "/health"),
    ("GET", "/scale/live"),
    ("GET", "/scale/capture/latest"),
    ("GET", "/scale/plate/photo"),
    ("POST", "/scale/tare"),
    ("POST", "/scale/capture"),
    ("POST", "/scale/plate/add"),
    ("POST", "/scale/plate/finish"),
    ("POST", "/scale/plate/undo"),
    ("POST", "/scale/plate/cancel"),
    ("POST", "/scale/capture/result"),
    ("POST", "/scale/capture/outcome"),
}
SIMULATION_ROUTES = {("POST", "/scale/simulate"), ("POST", "/scale/simulate/save")}


def log(message: str) -> None:
    print(f"{time.strftime('%H:%M:%S')} [bridge] {message}", flush=True)


# ------------------------------------------------------------------------------------------------
# Requests: checked, passed to the local API, photos moved to storage, answered once per id
# ------------------------------------------------------------------------------------------------
def route_allowed(method: str, path: str, allow_simulation: bool = False) -> bool:
    base, _, query = path.partition("?")
    if (method, base) == ("GET", "/scale/plate/photo"):
        return re.fullmatch(r"step=\d{1,3}", query) is not None
    if query:
        return False
    if (method, base) in SIMULATION_ROUTES:
        return allow_simulation
    return (method, base) in ALLOWED_ROUTES


LocalCall = Callable[[str, str, Optional[dict]], "tuple[int, Any]"]
PhotoStore = Callable[[bytes], str]


class ScaleUnreachable(Exception):
    pass


def replace_photos(value: Any, store: PhotoStore) -> Any:
    """Every "image_base64" becomes "image_path": the photo's place in the bucket."""
    if isinstance(value, list):
        return [replace_photos(v, store) for v in value]
    if not isinstance(value, dict):
        return value
    out: dict = {}
    for key, item in value.items():
        if key == "image_base64" and isinstance(item, str) and item:
            try:
                photo = base64.b64decode(item, validate=True)
            except (binascii.Error, ValueError):
                continue
            out["image_path"] = store(photo)
        else:
            out[key] = replace_photos(item, store)
    return out


class RequestHandler:
    """Runs each phone request once. A repeated id (the phone retrying) gets the same answer."""

    def __init__(self, call_local: LocalCall, store_photo: PhotoStore, allow_simulation: bool = False,
                 remember: int = 100) -> None:
        self.call_local = call_local
        self.store_photo = store_photo
        self.allow_simulation = allow_simulation
        self._answers: "OrderedDict[str, dict]" = OrderedDict()
        self._running: dict[str, asyncio.Future] = {}
        self._remember = remember

    async def handle(self, request: Any) -> Optional[dict]:
        if not isinstance(request, dict):
            return None
        req_id = request.get("id")
        if not isinstance(req_id, str) or not 0 < len(req_id) <= 64:
            return None
        if req_id in self._answers:
            return self._answers[req_id]
        if req_id in self._running:  # the same request arrived again while it is still running
            return await asyncio.shield(self._running[req_id])
        future: asyncio.Future = asyncio.get_running_loop().create_future()
        self._running[req_id] = future
        try:
            answer = await self._run(req_id, request)
        finally:
            self._running.pop(req_id, None)
        future.set_result(answer)
        self._answers[req_id] = answer
        while len(self._answers) > self._remember:
            self._answers.popitem(last=False)
        return answer

    async def _run(self, req_id: str, request: dict) -> dict:
        method = str(request.get("method", "")).upper()
        path = str(request.get("path", ""))
        body = request.get("body")
        if not route_allowed(method, path, self.allow_simulation):
            return {"id": req_id, "status": 403, "body": {"error": "ROUTE_NOT_ALLOWED"}}
        if body is not None and not isinstance(body, dict):
            return {"id": req_id, "status": 400, "body": {"error": "BAD_REQUEST"}}
        try:
            status, payload = await asyncio.to_thread(self.call_local, method, path, body)
        except ScaleUnreachable:
            return {"id": req_id, "status": 503, "body": {"error": "SCALE_APP_NOT_RUNNING"}}
        try:
            payload = await asyncio.to_thread(replace_photos, payload, self.store_photo)
        except Exception as exc:  # noqa: BLE001 - a failed upload must still answer the phone
            log(f"photo upload failed: {exc}")
            return {"id": req_id, "status": 502, "body": {"error": "PHOTO_UPLOAD_FAILED"}}
        answer = {"id": req_id, "status": status, "body": payload}
        if len(json.dumps(answer)) > MAX_MESSAGE_BYTES:
            return {"id": req_id, "status": 502, "body": {"error": "RESPONSE_TOO_LARGE"}}
        return answer


# ------------------------------------------------------------------------------------------------
# Pairing codes for the QR on the touchscreen
# ------------------------------------------------------------------------------------------------
class PairCodes:
    """Keeps a usable code for the QR at all times. A code works once for 10 minutes, so a new one
    is made when it is close to expiring, and whenever a claim starts (that claim used it up)."""

    LIFETIME_S = 600
    RENEW_BEFORE_S = 90

    def __init__(self, make: Callable[[], str], now: Callable[[], float] = time.time) -> None:
        self.make = make
        self.now = now
        self.code: Optional[str] = None
        self._valid_until = 0.0
        self._made_for: Optional[str] = "never"

    def current(self, session: Optional[str]) -> str:
        if self.code is None or self.now() > self._valid_until - self.RENEW_BEFORE_S or session != self._made_for:
            self.code = self.make()
            self._valid_until = self.now() + self.LIFETIME_S
            self._made_for = session
        return self.code


def link_url(scale_id: str, code: str) -> str:
    """What the QR holds. The app's scanner reads it, and so does the iPhone Camera app."""
    return f"miqdar://link?scale={scale_id}&code={code}"


# ------------------------------------------------------------------------------------------------
# The bridge: follows the claim, joins its channel, sends live status, answers requests
# ------------------------------------------------------------------------------------------------
class Transport(Protocol):
    def is_joined(self, topic: str) -> bool: ...
    async def join(self, topic: str) -> bool: ...
    async def leave(self, topic: str) -> None: ...
    async def send(self, topic: str, event: str, payload: dict) -> None: ...


class Bridge:
    def __init__(self, scale_id: str, transport: Transport, handler: RequestHandler,
                 live: Callable[[], "tuple[int, Any]"], photos: "Optional[PhotoUploader]" = None) -> None:
        self.scale_id = scale_id
        self.transport = transport
        self.handler = handler
        self.live = live
        self.photos = photos
        self.session: Optional[str] = None

    @property
    def joined(self) -> bool:
        # Asked of the transport: after a dropped connection it is no longer joined, and the next
        # claim check joins again.
        return bool(self.topic) and self.transport.is_joined(self.topic)  # type: ignore[arg-type]

    @property
    def topic(self) -> Optional[str]:
        return f"scale:{self.scale_id}:{self.session}" if self.session else None

    async def set_claim(self, session: Optional[str]) -> None:
        """Follows public.scale_claims: a new session means a new channel, none means silence."""
        if session == self.session:
            if session and not self.joined:
                await self._join()
            return
        if self.topic and self.joined:
            await self.transport.leave(self.topic)
            log("phone released the scale" if session is None else "another phone took over the scale")
        self.session = session
        if self.photos:
            self.photos.session = session
        if session:
            await self._join()

    async def _join(self) -> None:
        assert self.topic
        if await self.transport.join(self.topic):
            log(f"phone linked; channel {self.topic[:24]}...")

    async def on_message(self, topic: str, event: str, payload: Any) -> None:
        if topic != self.topic or not self.joined or event != "request":
            return
        answer = await self.handler.handle(payload)
        if answer is not None and topic == self.topic:
            await self.transport.send(topic, "response", answer)

    async def send_live(self) -> None:
        if not (self.topic and self.joined):
            return
        try:
            status, body = await asyncio.to_thread(self.live)
        except ScaleUnreachable:
            status, body = 503, {"error": "SCALE_APP_NOT_RUNNING"}
        await self.transport.send(self.topic, "live", {"status": status, "body": body})


# ------------------------------------------------------------------------------------------------
# The real pieces: local API, Supabase session, photo bucket, Realtime websocket
# ------------------------------------------------------------------------------------------------
class LocalApi:
    def __init__(self, port: int, token: str = "") -> None:
        self.base = f"http://127.0.0.1:{port}"
        self.token = token

    def call(self, method: str, path: str, body: Optional[dict] = None, timeout: float = 75) -> "tuple[int, Any]":
        headers = {"Content-Type": "application/json"}
        if self.token:
            headers["Authorization"] = f"Bearer {self.token}"
        data = json.dumps(body or {}).encode() if method == "POST" else None
        req = urllib.request.Request(self.base + path, data=data, method=method, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return resp.status, json.loads(resp.read() or b"{}")
        except urllib.error.HTTPError as err:
            try:
                return err.code, json.loads(err.read() or b"{}")
            except ValueError:
                return err.code, {"error": f"HTTP_{err.code}"}
        except (urllib.error.URLError, ConnectionError, TimeoutError, OSError) as err:
            raise ScaleUnreachable(str(err)) from None

    def live(self) -> "tuple[int, Any]":
        return self.call("GET", "/scale/live", timeout=3)


class Session:
    """The scale's own Supabase login, refreshed before it expires."""

    def __init__(self, key: str, email: str, password: str) -> None:
        self.key, self.email, self.password = key, email, password
        self.access_token = ""
        self._refresh_token = ""
        self._renew_at = 0.0

    def sign_in(self) -> None:
        self._take(supa.sign_in_with_password(self.key, self.email, self.password))

    def renew_if_due(self) -> bool:
        """True when the token changed."""
        if time.time() < self._renew_at:
            return False
        try:
            self._take(supa.refresh_session(self.key, self._refresh_token))
        except supa.SupabaseError:
            self.sign_in()
        return True

    def _take(self, answer: dict) -> None:
        self.access_token = answer["access_token"]
        self._refresh_token = answer["refresh_token"]
        self._renew_at = time.time() + int(answer.get("expires_in", 3600)) * 0.8


class PhotoUploader:
    def __init__(self, session: Session, scale_id: str) -> None:
        self.auth = session
        self.scale_id = scale_id
        self.session: Optional[str] = None  # the claim's session; photos are filed under it
        self._uploaded: set[str] = set()

    def store(self, photo: bytes) -> str:
        if not self.session:
            raise RuntimeError("no phone holds the scale")
        path = f"{self.scale_id}/{self.session}/{hashlib.sha256(photo).hexdigest()[:24]}.jpg"
        if path not in self._uploaded:
            # no-store: otherwise a phone that loses the scale could fetch it again from the cache.
            supa.request("POST", f"/storage/v1/object/{BUCKET}/{path}", apikey=self.auth.key,
                         token=self.auth.access_token, data=photo, content_type="image/jpeg",
                         headers={"cache-control": "no-store", "x-upsert": "true"}, timeout=30)
            self._uploaded.add(path)
        return path

    def delete_old(self, now: Optional[datetime] = None) -> int:
        now = now or datetime.now(timezone.utc)
        listing = lambda prefix: supa.request(  # noqa: E731
            "POST", f"/storage/v1/object/list/{BUCKET}", apikey=self.auth.key, token=self.auth.access_token,
            body={"prefix": prefix, "limit": 1000, "offset": 0},
        ) or []
        old: list[str] = []
        for folder in listing(f"{self.scale_id}/"):
            if folder.get("id") is not None:
                continue
            for item in listing(f"{self.scale_id}/{folder['name']}/"):
                created = item.get("created_at")
                if item.get("id") and created:
                    when = datetime.fromisoformat(created.replace("Z", "+00:00"))
                    if now - when > PHOTO_MAX_AGE:
                        old.append(f"{self.scale_id}/{folder['name']}/{item['name']}")
        for start in range(0, len(old), 100):
            supa.request("DELETE", f"/storage/v1/object/{BUCKET}", apikey=self.auth.key,
                         token=self.auth.access_token, body={"prefixes": old[start:start + 100]})
        return len(old)


class Realtime:
    """A Phoenix (Realtime protocol 1.0) websocket client for private broadcast channels."""

    def __init__(self, url: str, key: str, session: Session) -> None:
        self.ws_url = url.replace("https://", "wss://").replace("http://", "ws://") + \
            f"/realtime/v1/websocket?apikey={key}&vsn=1.0.0"
        self.auth = session
        self.ws: Any = None
        self.on_message: Callable[[str, str, Any], Awaitable[None]] = lambda *_: asyncio.sleep(0)
        self._refs = itertools.count(1)
        self._replies: dict[str, asyncio.Future] = {}
        self._join_refs: dict[str, str] = {}
        self.connected = asyncio.Event()

    async def run_forever(self) -> None:
        import websockets  # the Pi has python3-websockets; imported here so tests need no network
        delay = 1.0
        while True:
            try:
                async with websockets.connect(self.ws_url, max_size=2**21, open_timeout=15) as ws:
                    self.ws, delay = ws, 1.0
                    self._join_refs.clear()
                    self.connected.set()
                    log("connected to Supabase")
                    heartbeat = asyncio.create_task(self._heartbeat())
                    try:
                        async for raw in ws:
                            self._dispatch(json.loads(raw))
                    finally:
                        heartbeat.cancel()
                    # Supabase closes a quiet connection now and then; reconnecting at once is normal.
                    log("Supabase closed the connection; reconnecting")
            except asyncio.CancelledError:
                raise
            except Exception as exc:  # noqa: BLE001 - any network failure: wait and reconnect
                log(f"Supabase connection lost ({type(exc).__name__}); retrying in {delay:.0f} s")
            self.ws = None
            self.connected.clear()
            for future in self._replies.values():
                if not future.done():
                    future.set_result({"status": "error", "response": {"reason": "disconnected"}})
            self._replies.clear()
            await asyncio.sleep(delay)
            delay = min(delay * 2, 30.0)

    def _dispatch(self, msg: dict) -> None:
        ref = msg.get("ref")
        if msg.get("event") == "phx_reply" and ref in self._replies:
            future = self._replies.pop(ref)
            if not future.done():
                future.set_result(msg.get("payload") or {})
            return
        if msg.get("event") == "broadcast":
            inner = msg.get("payload") or {}
            topic = str(msg.get("topic", "")).removeprefix("realtime:")
            asyncio.get_running_loop().create_task(
                self.on_message(topic, str(inner.get("event", "")), inner.get("payload")))

    async def _push(self, topic: str, event: str, payload: dict, wait: bool = False,
                    join_ref: Optional[str] = None) -> dict:
        if self.ws is None:
            return {"status": "error", "response": {"reason": "not connected"}}
        ref = str(next(self._refs))
        future: Optional[asyncio.Future] = None
        if wait:
            future = asyncio.get_running_loop().create_future()
            self._replies[ref] = future
        message = {"topic": f"realtime:{topic}" if topic != "phoenix" else topic, "event": event,
                   "payload": payload, "ref": ref}
        if join_ref or self._join_refs.get(topic):
            message["join_ref"] = join_ref or self._join_refs[topic]
        try:
            await self.ws.send(json.dumps(message))
        except Exception:  # noqa: BLE001
            self._replies.pop(ref, None)
            return {"status": "error", "response": {"reason": "send failed"}}
        if future is None:
            return {"status": "ok"}
        try:
            return await asyncio.wait_for(future, 10)
        except asyncio.TimeoutError:
            self._replies.pop(ref, None)
            return {"status": "error", "response": {"reason": "timeout"}}

    async def _heartbeat(self) -> None:
        while True:
            await asyncio.sleep(25)
            await self._push("phoenix", "heartbeat", {})

    def is_joined(self, topic: str) -> bool:
        return self.ws is not None and topic in self._join_refs

    async def join(self, topic: str) -> bool:
        await self.connected.wait()
        join_ref = str(next(self._refs))
        reply = await self._push(topic, "phx_join", {
            "config": {"broadcast": {"self": False, "ack": False}, "presence": {"key": ""}, "private": True},
            "access_token": self.auth.access_token,
        }, wait=True, join_ref=join_ref)
        if reply.get("status") == "ok":
            self._join_refs[topic] = join_ref
            return True
        log(f"could not join the channel: {str(reply.get('response'))[:120]}")
        return False

    async def leave(self, topic: str) -> None:
        await self._push(topic, "phx_leave", {})
        self._join_refs.pop(topic, None)

    async def send(self, topic: str, event: str, payload: dict) -> None:
        await self._push(topic, "broadcast", {"type": "broadcast", "event": event, "payload": payload})

    async def new_token(self) -> None:
        for topic in list(self._join_refs):
            await self._push(topic, "access_token", {"access_token": self.auth.access_token})


# ------------------------------------------------------------------------------------------------
# Main loop
# ------------------------------------------------------------------------------------------------
def load_env() -> None:
    env = ROOT / ".env"
    if not env.exists():
        return
    for line in env.read_text().splitlines():
        if "=" in line and not line.lstrip().startswith("#"):
            key, value = line.split("=", 1)
            os.environ.setdefault(key.strip(), value.strip().strip('"').strip("'"))


async def run(port: int, parent_pid: Optional[int]) -> None:
    load_env()
    needed = ["SUPABASE_URL", "SUPABASE_PUBLISHABLE_KEY", "MIQDAR_SCALE_ID", "MIQDAR_SCALE_EMAIL",
              "MIQDAR_SCALE_PASSWORD"]
    missing = [name for name in needed if not os.environ.get(name)]
    if missing:
        log(f"not started: {', '.join(missing)} missing from .env (see supabase/register_scale.py)")
        return
    key, scale_id = os.environ["SUPABASE_PUBLISHABLE_KEY"], os.environ["MIQDAR_SCALE_ID"]
    session = Session(key, os.environ["MIQDAR_SCALE_EMAIL"], os.environ["MIQDAR_SCALE_PASSWORD"])
    while True:
        try:
            await asyncio.to_thread(session.sign_in)
            break
        except Exception as exc:  # noqa: BLE001 - no internet yet at boot: keep trying
            log(f"sign-in failed ({str(exc)[:80]}); retrying in 10 s")
            await asyncio.sleep(10)
    log(f"signed in as scale {scale_id}")

    local = LocalApi(port, os.environ.get("MIQDAR_API_TOKEN", "").strip())
    photos = PhotoUploader(session, scale_id)
    realtime = Realtime(os.environ["SUPABASE_URL"], key, session)
    handler = RequestHandler(local.call, photos.store,
                             allow_simulation=os.environ.get("MIQDAR_BRIDGE_ALLOW_SIMULATION") == "1")
    bridge = Bridge(scale_id, realtime, handler, local.live, photos)
    realtime.on_message = bridge.on_message

    codes = PairCodes(lambda: supa.rpc(key, session.access_token, "scale_new_pair_code",
                                       {"p_scale_id": scale_id})[0]["code"])  # type: ignore[index]

    async def follow_claim() -> None:
        while True:
            try:
                if await asyncio.to_thread(session.renew_if_due):
                    await realtime.new_token()
                rows = await asyncio.to_thread(
                    supa.rpc, key, session.access_token, "scale_current_claim", {"p_scale_id": scale_id})
                holder = rows[0]["session"] if rows else None  # type: ignore[index]
                await bridge.set_claim(holder)
                code = await asyncio.to_thread(codes.current, holder)
                # The touchscreen draws the QR from this; its answer says if someone tapped Release Phone.
                try:
                    _, reply = await asyncio.to_thread(local.call, "POST", "/scale/cloud/state", {
                        "scale_id": scale_id, "code": code, "url": link_url(scale_id, code),
                        "linked": holder is not None,
                    }, 5)
                except ScaleUnreachable:
                    reply = {}
                if isinstance(reply, dict) and reply.get("release") and holder:
                    await asyncio.to_thread(supa.rpc, key, session.access_token, "scale_release",
                                            {"p_scale_id": scale_id})
                    log("released the phone from the touchscreen")
                    await bridge.set_claim(None)
            except Exception as exc:  # noqa: BLE001 - offline for a moment: keep the last state
                log(f"claim check failed ({str(exc)[:80]})")
            await asyncio.sleep(CLAIM_POLL_S)

    async def send_live() -> None:
        while True:
            started = time.monotonic()
            try:
                await bridge.send_live()
            except Exception as exc:  # noqa: BLE001
                log(f"live status failed ({str(exc)[:80]})")
            await asyncio.sleep(max(0.05, LIVE_INTERVAL_S - (time.monotonic() - started)))

    async def clean_photos() -> None:
        while True:
            try:
                deleted = await asyncio.to_thread(photos.delete_old)
                if deleted:
                    log(f"deleted {deleted} photo(s) older than a day")
            except Exception as exc:  # noqa: BLE001
                log(f"photo cleanup failed ({str(exc)[:80]})")
            await asyncio.sleep(3600)

    async def watch_parent() -> None:
        while parent_pid:
            try:
                os.kill(parent_pid, 0)
            except OSError:
                log("the scale app stopped; bridge stopping")
                return
            await asyncio.sleep(5)
        await asyncio.Event().wait()

    tasks = [asyncio.create_task(t) for t in
             (realtime.run_forever(), follow_claim(), send_live(), clean_photos())]
    await watch_parent()
    for task in tasks:
        task.cancel()


def main() -> None:
    parser = argparse.ArgumentParser(description="Miqdar cloud bridge (see the top of this file).")
    parser.add_argument("--port", type=int, default=8080, help="the local scale API's port")
    parser.add_argument("--parent-pid", type=int, help="stop when this process (app.py) stops")
    args = parser.parse_args()
    try:
        asyncio.run(run(args.port, args.parent_pid))
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
