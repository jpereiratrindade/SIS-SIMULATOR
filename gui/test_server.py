"""Unit and HTTP/SSE integration tests for SIS-SIMULATOR."""
import json
import time
import unittest
import urllib.request
from pathlib import Path

from gui import bridge, rc2_compat, server


class _FakeJoystick:
    def __init__(self, engine, cal):
        self.engine = engine
        self.cal = cal
        self.axes = {
            ch: (-1.0 if ch == "throttle" else 0.0)
            for ch in engine.rc2link.CHANNELS
        }
        buttons = [code for pair in engine.rc2_joystick.DIAL_BUTTONS.values() for code in pair]
        self.pressed = dict.fromkeys(buttons, False)

    def update(self, raw):
        rc2_js = self.engine.rc2_joystick
        for ch, r in zip(self.engine.rc2link.CHANNELS, raw):
            self.axes[ch] = rc2_js.normalize(r, self.cal[ch])
        for ch, (low, high) in rc2_js.DIAL_BUTTONS.items():
            x = self.axes[ch]
            self.pressed[low] = x <= -(rc2_js.DIAL_RELEASE if self.pressed[low] else rc2_js.DIAL_PRESS)
            self.pressed[high] = x >= (rc2_js.DIAL_RELEASE if self.pressed[high] else rc2_js.DIAL_PRESS)


class CompatAndEngineTests(unittest.TestCase):
    def test_resolve_engine_root_default_and_missing(self):
        root = rc2_compat.resolve_engine_root()
        self.assertTrue((root / "duml.py").is_file())
        self.assertTrue((root / "rc2link.py").is_file())
        self.assertTrue((root / "rc2_joystick.py").is_file())
        with self.assertRaises(FileNotFoundError):
            rc2_compat.resolve_engine_root("/nonexistent/dji-rc2-engine")

    def test_load_engine_duml_and_normalization(self):
        engine = rc2_compat.load_engine()
        pkt = engine.duml.build(
            engine.rc2link.PC,
            engine.rc2link.RC,
            0x34EB,
            0x40,
            0x06,
            0x01,
            b"",
        )
        self.assertEqual(pkt.hex(" "), "55 0d 04 33 0a 06 eb 34 40 06 01 74 24")
        parsed = engine.duml.Parser().feed(pkt)
        self.assertEqual(len(parsed), 1)
        self.assertEqual(parsed[0].seq, 0x34EB)

        cal = engine.rc2_joystick.load_calibration(Path("/nonexistent"))
        self.assertEqual(
            engine.rc2_joystick.to_output(engine.rc2_joystick.normalize(364, cal["throttle"])),
            -32768,
        )
        self.assertEqual(
            engine.rc2_joystick.to_output(engine.rc2_joystick.normalize(1024, cal["roll"])),
            0,
        )
        self.assertEqual(
            engine.rc2_joystick.to_output(engine.rc2_joystick.normalize(1684, cal["roll"])),
            32767,
        )


class BridgeStateAndServerTests(unittest.TestCase):
    def test_initial_failsafe_and_sse_stream(self):
        engine = rc2_compat.load_engine()
        cal = engine.rc2_joystick.load_calibration(Path("/nonexistent"))
        js = _FakeJoystick(engine, cal)
        state = bridge.BridgeState(
            engine=engine,
            cal=cal,
            nodes=["/dev/input/event99", "/dev/input/js99"],
            target_rate=100,
            throttle_half=False,
            config_path="/nonexistent",
        )

        _, initial = state.snapshot()
        self.assertFalse(initial["connected"])
        self.assertTrue(initial["failsafe"])
        self.assertEqual(initial["channels"]["throttle"]["out"], -32768)
        self.assertEqual(initial["channels"]["roll"]["out"], 0)

        srv = server.start_web_server(state, "127.0.0.1", 0)
        try:
            for path, marker in [
                ("/", "SIS-SIMULATOR"),
                ("/style.css", ".bipolar-track"),
                ("/app.js", "EventSource"),
            ]:
                with urllib.request.urlopen(srv.url + path, timeout=2) as resp:
                    self.assertEqual(resp.status, 200)
                    self.assertIn(marker, resp.read().decode("utf-8"))

            with urllib.request.urlopen(srv.url + "/api/state", timeout=2) as resp:
                self.assertEqual(resp.status, 200)
                api_state = json.loads(resp.read().decode("utf-8"))
                self.assertEqual(
                    set(api_state["channels"].keys()),
                    {"roll", "pitch", "throttle", "yaw", "left_dial", "right_dial"},
                )
                self.assertEqual(len(api_state["buttons"]), 4)
                self.assertEqual(api_state["device_nodes"], ["/dev/input/event99", "/dev/input/js99"])

            with urllib.request.urlopen(srv.url + "/events", timeout=3) as sse:
                self.assertEqual(sse.status, 200)
                first_line = sse.readline().decode("utf-8")
                self.assertTrue(first_line.startswith("data: "))
                sse.readline()

                sample = (1684, 364, 1354, 1024, 364, 1684)
                js.update(sample)
                state.update_sample(sample, js)

                live = None
                deadline = time.monotonic() + 2.0
                while time.monotonic() < deadline:
                    line = sse.readline().decode("utf-8")
                    if not line:
                        break
                    if line.startswith("data: "):
                        candidate = json.loads(line[6:])
                        if candidate.get("connected"):
                            live = candidate
                            break
                self.assertIsNotNone(live)
                self.assertEqual(live["channels"]["roll"]["out"], 32767)
                self.assertEqual(live["channels"]["pitch"]["out"], -32768)
                self.assertEqual([b["pressed"] for b in live["buttons"]], [True, False, False, True])
        finally:
            t0 = time.monotonic()
            srv.stop()
            elapsed = time.monotonic() - t0
            self.assertLess(elapsed, 1.0)


if __name__ == "__main__":
    unittest.main()
