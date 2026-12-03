"""The cloud bridge (cloud_bridge.py, ticket #47) with a fake channel, scale and photo store: no network."""
from __future__ import annotations

import asyncio
import base64
import json
import unittest

import cloud_bridge as cb

JPEG = b"\xff\xd8\xff\xe0" + b"x" * 100 + b"\xff\xd9"
B64 = base64.b64encode(JPEG).decode()


class FakeScale:
    def __init__(self) -> None:
        self.calls: list[tuple[str, str, object]] = []
        self.up = True

    def call(self, method: str, path: str, body: object = None) -> tuple[int, object]:
        if not self.up:
            raise cb.ScaleUnreachable("connection refused")
        self.calls.append((method, path, body))
        if path == "/scale/capture/latest":
            return 200, {"event_id": "e1", "weight_g": 180, "image_base64": B64}
        if path == "/scale/plate/add":
            return 409, {"error": "EMPTY_SCALE", "message": "Nothing on the scale"}
        if path == "/scale/capture":
            return 200, {"event_id": "e2", "image_base64": B64, "steps": [{"image_base64": B64}]}
        return 200, {"ok": True}

    def live(self) -> tuple[int, object]:
        if not self.up:
            raise cb.ScaleUnreachable("connection refused")
        return 200, {"live_weight_g": 12.5, "is_stable": True}


class FakeStore:
    def __init__(self, fail: bool = False) -> None:
        self.stored: list[bytes] = []
        self.fail = fail

    def __call__(self, photo: bytes) -> str:
        if self.fail:
            raise RuntimeError("storage down")
        self.stored.append(photo)
        return f"sim/s1/{len(self.stored)}.jpg"


class FakeTransport:
    def __init__(self, join_ok: bool = True) -> None:
        self.joined: set[str] = set()
        self.join_ok = join_ok
        self.log: list[tuple] = []
        self.sent: list[tuple[str, str, dict]] = []

    def is_joined(self, topic: str) -> bool:
        return topic in self.joined

    async def join(self, topic: str) -> bool:
        self.log.append(("join", topic))
        if self.join_ok:
            self.joined.add(topic)
        return self.join_ok

    async def leave(self, topic: str) -> None:
        self.log.append(("leave", topic))
        self.joined.discard(topic)

    async def send(self, topic: str, event: str, payload: dict) -> None:
        self.sent.append((topic, event, payload))


def run(coro):
    return asyncio.run(coro)


class RoutesTest(unittest.TestCase):
    def test_the_app_routes_pass(self) -> None:
        for method, path in [("GET", "/scale/live"), ("POST", "/scale/capture"), ("POST", "/scale/tare"),
                             ("POST", "/scale/plate/add"), ("POST", "/scale/plate/undo"),
                             ("POST", "/scale/capture/outcome"), ("GET", "/scale/plate/photo?step=2")]:
            self.assertTrue(cb.route_allowed(method, path), path)

    def test_everything_else_is_refused(self) -> None:
        for method, path in [("GET", "/foods"), ("POST", "/meals"), ("GET", "/history"), ("POST", "/recognize"),
                             ("GET", "/scale/capture"), ("POST", "/scale/live"), ("GET", "/scale/live?x=1"),
                             ("GET", "/scale/plate/photo?step=../x"), ("GET", "/scale/plate/photo"),
                             ("POST", "/scale/../meals"), ("DELETE", "/scale/tare")]:
            self.assertFalse(cb.route_allowed(method, path), path)

    def test_simulation_routes_only_when_allowed(self) -> None:
        self.assertFalse(cb.route_allowed("POST", "/scale/simulate"))
        self.assertTrue(cb.route_allowed("POST", "/scale/simulate", allow_simulation=True))


class RequestHandlerTest(unittest.TestCase):
    def setUp(self) -> None:
        self.scale, self.store = FakeScale(), FakeStore()
        self.handler = cb.RequestHandler(self.scale.call, self.store)

    def test_photo_goes_to_storage_and_its_path_comes_back(self) -> None:
        answer = run(self.handler.handle({"id": "r1", "method": "GET", "path": "/scale/capture/latest"}))
        self.assertEqual(answer["status"], 200)
        self.assertNotIn("image_base64", json.dumps(answer))
        self.assertEqual(answer["body"]["image_path"], "sim/s1/1.jpg")
        self.assertEqual(self.store.stored, [JPEG])

    def test_photos_nested_in_lists_are_moved_too(self) -> None:
        answer = run(self.handler.handle({"id": "r1", "method": "POST", "path": "/scale/capture", "body": {}}))
        self.assertNotIn("image_base64", json.dumps(answer))
        self.assertIn("image_path", answer["body"]["steps"][0])

    def test_a_repeated_request_runs_once(self) -> None:
        async def twice():
            req = {"id": "cap-1", "method": "POST", "path": "/scale/capture", "body": {}}
            return await asyncio.gather(self.handler.handle(req), self.handler.handle(req))
        first, second = run(twice())
        self.assertEqual(first, second)
        self.assertEqual(len([c for c in self.scale.calls if c[1] == "/scale/capture"]), 1)
        run(self.handler.handle({"id": "cap-1", "method": "POST", "path": "/scale/capture", "body": {}}))
        self.assertEqual(len([c for c in self.scale.calls if c[1] == "/scale/capture"]), 1)

    def test_scale_errors_pass_through_with_their_status(self) -> None:
        answer = run(self.handler.handle({"id": "r2", "method": "POST", "path": "/scale/plate/add", "body": {}}))
        self.assertEqual(answer["status"], 409)
        self.assertEqual(answer["body"]["error"], "EMPTY_SCALE")

    def test_scale_app_down_says_so(self) -> None:
        self.scale.up = False
        answer = run(self.handler.handle({"id": "r3", "method": "GET", "path": "/scale/live"}))
        self.assertEqual((answer["status"], answer["body"]["error"]), (503, "SCALE_APP_NOT_RUNNING"))

    def test_refused_route_never_reaches_the_scale(self) -> None:
        answer = run(self.handler.handle({"id": "r4", "method": "POST", "path": "/meals", "body": {}}))
        self.assertEqual(answer["status"], 403)
        self.assertEqual(self.scale.calls, [])

    def test_failed_upload_answers_with_an_error(self) -> None:
        handler = cb.RequestHandler(self.scale.call, FakeStore(fail=True))
        answer = run(handler.handle({"id": "r5", "method": "GET", "path": "/scale/capture/latest"}))
        self.assertEqual(answer["body"]["error"], "PHOTO_UPLOAD_FAILED")

    def test_malformed_requests_are_ignored(self) -> None:
        for bad in [None, "x", {"method": "GET"}, {"id": "", "path": "/scale/live"}, {"id": "y" * 65}]:
            self.assertIsNone(run(self.handler.handle(bad)))


class BridgeTest(unittest.TestCase):
    def setUp(self) -> None:
        self.scale, self.transport = FakeScale(), FakeTransport()
        self.bridge = cb.Bridge("sim", self.transport, cb.RequestHandler(self.scale.call, FakeStore()),
                                self.scale.live)

    def test_silent_without_a_phone(self) -> None:
        run(self.bridge.set_claim(None))
        run(self.bridge.send_live())
        self.assertEqual((self.transport.log, self.transport.sent), ([], []))

    def test_a_claim_joins_its_channel_and_sends_live_status(self) -> None:
        run(self.bridge.set_claim("s1"))
        run(self.bridge.send_live())
        self.assertEqual(self.transport.log, [("join", "scale:sim:s1")])
        topic, event, payload = self.transport.sent[0]
        self.assertEqual((topic, event, payload["status"]), ("scale:sim:s1", "live", 200))
        self.assertEqual(payload["body"]["live_weight_g"], 12.5)

    def test_takeover_leaves_the_old_channel(self) -> None:
        run(self.bridge.set_claim("s1"))
        run(self.bridge.set_claim("s2"))
        self.assertEqual(self.transport.log,
                         [("join", "scale:sim:s1"), ("leave", "scale:sim:s1"), ("join", "scale:sim:s2")])

    def test_requests_on_an_old_channel_are_ignored(self) -> None:
        run(self.bridge.set_claim("s1"))
        run(self.bridge.set_claim("s2"))
        run(self.bridge.on_message("scale:sim:s1", "request", {"id": "a", "method": "POST", "path": "/scale/tare"}))
        self.assertEqual(self.scale.calls, [])
        run(self.bridge.on_message("scale:sim:s2", "request", {"id": "b", "method": "POST", "path": "/scale/tare"}))
        self.assertEqual(self.transport.sent[-1][1:], ("response", {"id": "b", "status": 200, "body": {"ok": True}}))

    def test_a_refused_join_is_tried_again_on_the_next_check(self) -> None:
        self.transport.join_ok = False
        run(self.bridge.set_claim("s1"))
        self.transport.join_ok = True
        run(self.bridge.set_claim("s1"))
        self.assertEqual(self.transport.log, [("join", "scale:sim:s1"), ("join", "scale:sim:s1")])
        self.assertTrue(self.bridge.joined)

    def test_after_a_dropped_connection_it_joins_again(self) -> None:
        run(self.bridge.set_claim("s1"))
        self.transport.joined.clear()  # the websocket dropped and reconnected
        run(self.bridge.set_claim("s1"))
        self.assertEqual(self.transport.log.count(("join", "scale:sim:s1")), 2)

    def test_release_leaves_and_goes_quiet(self) -> None:
        run(self.bridge.set_claim("s1"))
        run(self.bridge.set_claim(None))
        run(self.bridge.send_live())
        self.assertEqual(self.transport.log[-1], ("leave", "scale:sim:s1"))
        self.assertEqual(self.transport.sent, [])

    def test_live_status_says_when_the_scale_app_is_down(self) -> None:
        run(self.bridge.set_claim("s1"))
        self.scale.up = False
        run(self.bridge.send_live())
        self.assertEqual(self.transport.sent[-1][2], {"status": 503, "body": {"error": "SCALE_APP_NOT_RUNNING"}})


class PairCodesTest(unittest.TestCase):
    def setUp(self) -> None:
        self.t = 1000.0
        self.made = 0

        def make() -> str:
            self.made += 1
            return f"code{self.made}"
        self.codes = cb.PairCodes(make, now=lambda: self.t)

    def test_one_code_is_kept_while_it_is_valid(self) -> None:
        self.assertEqual(self.codes.current(None), "code1")
        self.t += 300
        self.assertEqual(self.codes.current(None), "code1")

    def test_a_new_code_before_the_old_one_expires(self) -> None:
        self.codes.current(None)
        self.t += 600 - 60
        self.assertEqual(self.codes.current(None), "code2")

    def test_a_claim_uses_the_code_up_so_a_new_one_is_made(self) -> None:
        self.codes.current(None)
        self.assertEqual(self.codes.current("s1"), "code2")
        self.assertEqual(self.codes.current("s1"), "code2")
        self.assertEqual(self.codes.current("s2"), "code3")   # another phone took over
        self.assertEqual(self.codes.current(None), "code4")   # released

    def test_link_url(self) -> None:
        self.assertEqual(cb.link_url("miqdar-1", "abc"), "miqdar://link?scale=miqdar-1&code=abc")
        self.assertFalse(cb.route_allowed("POST", "/scale/cloud/state"))  # phones can never set the QR


if __name__ == "__main__":
    unittest.main()
