"""Linking a phone over the internet, on the scale's side (ticket #49): the touchscreen's QR screen and
the code the cloud bridge hands to app.py. Needs no window, network or hardware."""
from __future__ import annotations

import time
import unittest
from types import SimpleNamespace

import app as scale_app

CLOUD = {"scale_id": "miqdar-1", "code": "3f9a2c71b0", "url": "miqdar://link?scale=miqdar-1&code=3f9a2c71b0",
         "linked": False}


class Painter:
    def __init__(self) -> None:
        self.texts: list[str] = []
        self.rects = 0

    def rect(self, *_):
        self.rects += 1

    def round(self, *_):
        pass

    def text(self, _x, _y, value, *_):
        self.texts.append(str(value))


def draw(state: dict) -> tuple[list[str], Painter]:
    painter = Painter()
    return [b[4] for b in scale_app.draw_screen(painter, state)], painter


class LinkScreenTest(unittest.TestCase):
    def test_weigh_offers_link_a_phone_while_the_bridge_reports(self) -> None:
        actions, painter = draw({"screen": "weigh", "cloud": CLOUD, "address": "http://10.0.0.2:8080"})
        self.assertIn("link", actions)
        self.assertIn("Link a Phone", painter.texts)
        self.assertNotIn("http://10.0.0.2:8080", painter.texts)

    def test_without_the_bridge_the_address_shows_as_before(self) -> None:
        actions, painter = draw({"screen": "weigh", "address": "http://10.0.0.2:8080"})
        self.assertNotIn("link", actions)
        self.assertIn("http://10.0.0.2:8080", painter.texts)

    def test_the_qr_and_the_typed_code_are_shown(self) -> None:
        actions, painter = draw({"screen": "link", "cloud": CLOUD})
        self.assertEqual(actions, ["exit", "done"])
        self.assertIn("miqdar-1  3f9a2 c71b0", painter.texts)
        if scale_app.HAS_QR:
            self.assertGreater(painter.rects, 100)  # the QR's dark modules

    def test_linked_keeps_the_qr_and_offers_release(self) -> None:
        actions, painter = draw({"screen": "link", "cloud": dict(CLOUD, linked=True)})
        self.assertIn("release_phone", actions)
        self.assertIn("A phone is linked", painter.texts)
        self.assertIn("miqdar-1  3f9a2 c71b0", painter.texts)

    @unittest.skipUnless(scale_app.HAS_QR, "qrcode is not installed")
    def test_qr_matrix_is_square_and_cached(self) -> None:
        first = scale_app.qr_matrix(CLOUD["url"])
        self.assertIsNotNone(first)
        self.assertEqual(len(first), len(first[0]))
        self.assertIs(scale_app.qr_matrix(CLOUD["url"]), first)


class CloudStateTest(unittest.TestCase):
    def adapter(self) -> SimpleNamespace:
        hw = SimpleNamespace(cloud=None, cloud_at=0.0, cloud_release=False)
        hw.record = lambda payload: scale_app.ScaleHardwareAdapter.record_cloud_state(hw, payload)
        hw.status = lambda: scale_app.ScaleHardwareAdapter.cloud_status(hw)
        return hw

    def test_the_report_is_kept_and_goes_stale(self) -> None:
        hw = self.adapter()
        self.assertIsNone(hw.status())
        self.assertEqual(hw.record(dict(CLOUD, extra="ignored")), {"release": False})
        self.assertEqual(hw.status(), CLOUD)
        hw.cloud_at = time.time() - 11
        self.assertIsNone(hw.status())

    def test_release_phone_is_handed_to_the_bridge_once(self) -> None:
        hw = self.adapter()
        hw.cloud_release = True
        self.assertEqual(hw.record(CLOUD), {"release": True})
        self.assertEqual(hw.record(CLOUD), {"release": False})


if __name__ == "__main__":
    unittest.main()
