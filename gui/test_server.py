"""Unit and HTTP/SSE integration tests for SIS-SIMULATOR."""
import json
import tempfile
import time
import unittest
import urllib.error
import urllib.request
from pathlib import Path

from gui import bridge, rc2_compat, rc2_features, rc2_probe, server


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


class RC2FullFeaturesTests(unittest.TestCase):
    def _post_json(self, url, payload):
        data = json.dumps(payload).encode("utf-8")
        req = urllib.request.Request(
            url,
            data=data,
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        try:
            with urllib.request.urlopen(req, timeout=2) as resp:
                return resp.status, json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as err:
            with err:
                return err.code, json.loads(err.read().decode("utf-8"))

    def test_remap_axes_modes(self):
        base = {
            "roll": 0.25,
            "pitch": 0.5,
            "throttle": -0.75,
            "yaw": -0.4,
            "left_dial": 0.3,
            "right_dial": -0.2,
        }
        m2 = rc2_features.remap_axes(base, "mode2")
        self.assertEqual(m2, base)

        m1 = rc2_features.remap_axes(base, "mode1")
        self.assertEqual(m1["pitch"], -0.75)
        self.assertEqual(m1["throttle"], 0.5)
        self.assertEqual(m1["roll"], 0.25)
        self.assertEqual(m1["yaw"], -0.4)
        self.assertEqual(m1["left_dial"], 0.3)

        m3 = rc2_features.remap_axes(base, "mode3")
        self.assertEqual(m3["roll"], -0.4)
        self.assertEqual(m3["yaw"], 0.25)
        self.assertEqual(m3["pitch"], -0.75)
        self.assertEqual(m3["throttle"], 0.5)

    def test_csc_detector_down_in_down_out_latch_and_reset(self):
        csc = rc2_features.CSCDetector(hold_s=0.8, threshold=0.78)
        down_in = {"roll": -0.9, "pitch": -0.9, "throttle": -0.9, "yaw": 0.9}
        down_out = {"roll": 0.9, "pitch": -0.9, "throttle": -0.9, "yaw": -0.9}
        neutral = {"roll": 0.0, "pitch": 0.0, "throttle": -1.0, "yaw": 0.0}

        prog, trig = csc.update(down_in, now=10.0)
        self.assertEqual(prog, 0.0)
        self.assertFalse(trig)

        prog, trig = csc.update(down_in, now=10.4)
        self.assertAlmostEqual(prog, 0.5, places=2)
        self.assertFalse(trig)

        prog, trig = csc.update(down_in, now=10.85)
        self.assertEqual(prog, 1.0)
        self.assertTrue(trig)

        # Latched while held in CSC corner
        prog, trig = csc.update(down_in, now=11.5)
        self.assertEqual(prog, 1.0)
        self.assertFalse(trig)

        # Release and test down-out
        prog, trig = csc.update(neutral, now=11.6)
        self.assertEqual(prog, 0.0)
        self.assertFalse(trig)

        csc.update(down_out, now=12.0)
        prog, trig = csc.update(down_out, now=12.85)
        self.assertTrue(trig)

        csc.reset()
        prog, trig = csc.update(down_out, now=13.0)
        self.assertEqual(prog, 0.0)
        self.assertFalse(trig)

        # Circular-gimbal corner (~0.68 on 45-deg diagonals) must trigger default CSCDetector
        csc_circ = rc2_features.CSCDetector()
        circ_in = {"roll": -0.68, "pitch": -0.68, "throttle": -0.68, "yaw": 0.68}
        csc_circ.update(circ_in, now=20.0)
        prog_c, trig_c = csc_circ.update(circ_in, now=20.68)
        self.assertEqual(prog_c, 1.0)
        self.assertTrue(trig_c)

    def test_passive_packet_inspector_and_custom_button_map(self):
        engine = rc2_compat.load_engine()
        with tempfile.TemporaryDirectory() as tmp:
            map_path = Path(tmp) / "button_map.json"
            map_path.write_text(
                json.dumps({
                    "version": 1,
                    "rules": [
                        {"control": "c1", "cmd": "06/05", "offset": 2, "mask": 16, "mode": "bitmask"},
                        {"control": "shutter", "cmd": "06/05", "offset": 2, "mask": 32, "mode": "bitmask"},
                        {
                            "control": "flight_mode",
                            "cmd": "06/05",
                            "offset": 1,
                            "mask": 255,
                            "mode": "enum",
                            "values": {"0": "CINE", "1": "NORMAL", "2": "SPORT"},
                        },
                    ],
                }),
                encoding="utf-8",
            )
            ctrl = rc2_features.RC2FeatureController(button_map_path=map_path)

            pkt_id = engine.duml.Packet(
                engine.duml.build(0x0D, 0x2A, 0x0751, 0x40, 0x00, 0x81, b"rc331\x00\x00\x00")
            )
            ctrl.observe_duml_packet(pkt_id)
            info = ctrl.device_info_snapshot()
            self.assertEqual(info["model_code"], "rc331")
            self.assertEqual(info["model_name"], "DJI RC 2 (RC331)")
            self.assertTrue(info["button_map_loaded"])

            pkt_btn = engine.duml.Packet(
                engine.duml.build(0x06, 0x0A, 0x0100, 0x00, 0x06, 0x05, b"\x00\x02\x30")
            )
            decoded = ctrl.observe_duml_packet(pkt_btn)
            self.assertEqual(decoded["flight_mode"], "SPORT")
            self.assertTrue(decoded["c1"])
            self.assertTrue(decoded["shutter"])
            snap = ctrl.snapshot()
            self.assertEqual(snap["flight_mode"], "SPORT")
            self.assertEqual(snap["c1_seq"], 1)
            self.assertEqual(snap["shutter_seq"], 1)
            self.assertEqual(snap["photo_count"], 1)
            self.assertEqual(snap["gimbal_preset"], "nadir")

    def test_http_post_control_and_calibration_endpoints(self):
        engine = rc2_compat.load_engine()
        cal = engine.rc2_joystick.load_calibration(Path("/nonexistent"))
        js = _FakeJoystick(engine, cal)
        with tempfile.TemporaryDirectory() as tmp:
            cfg_path = Path(tmp) / "calibration.json"
            prefs_path = Path(tmp) / "rc2_prefs.json"
            features = rc2_features.RC2FeatureController(prefs_path=prefs_path)
            state = bridge.BridgeState(
                engine=engine,
                cal=cal,
                nodes=["/dev/input/event99"],
                target_rate=100,
                throttle_half=False,
                config_path=cfg_path,
                features=features,
            )
            srv = server.start_web_server(state, "127.0.0.1", 0)
            try:
                code, res = self._post_json(
                    srv.url + "/api/rc2/control",
                    {"flight_mode": "SPORT", "rth_altitude_m": 45, "action": "toggle_record"},
                )
                self.assertEqual(code, 200)
                self.assertTrue(res["ok"])
                self.assertEqual(res["rc2"]["flight_mode"], "SPORT")
                self.assertEqual(res["rc2"]["rth_altitude_m"], 45.0)
                self.assertTrue(res["rc2"]["recording"])

                code_bad, res_bad = self._post_json(
                    srv.url + "/api/rc2/control",
                    {"flight_mode": "INVALID_MODE"},
                )
                self.assertEqual(code_bad, 400)
                self.assertFalse(res_bad["ok"])

                code_cal, res_cal = self._post_json(
                    srv.url + "/api/calibration",
                    {"channels": {"roll": {"deadzone": 0.05, "invert": True}}, "save": True},
                )
                self.assertEqual(code_cal, 200)
                self.assertTrue(res_cal["ok"])
                self.assertTrue(res_cal["has_calibration"])
                self.assertEqual(res_cal["calibration"]["roll"]["deadzone"], 0.05)
                self.assertTrue(res_cal["calibration"]["roll"]["invert"])
                self.assertTrue(cfg_path.is_file())

                code_cal_bad, _ = self._post_json(
                    srv.url + "/api/calibration",
                    {"channels": {"roll": {"deadzone": 0.9}}},
                )
                self.assertEqual(code_cal_bad, 400)
            finally:
                srv.stop()

    def test_probe_analyze_deltas_and_generate_button_map(self):
        base = [("06/05", b"\x00\x01\x00")]
        act_c1 = [("06/05", b"\x00\x01\x10")]
        act_c = [("06/05", b"\x00\x00\x00")]
        act_s = [("06/05", b"\x00\x02\x00")]

        delta_c1 = rc2_probe.analyze_packet_deltas(base, act_c1)
        self.assertEqual(len(delta_c1["changed_bytes"]), 1)
        self.assertTrue(delta_c1["changed_bytes"][0]["is_single_bit"])

        findings = {
            "c1": delta_c1,
            "flight_mode_C": rc2_probe.analyze_packet_deltas(base, act_c),
            "flight_mode_S": rc2_probe.analyze_packet_deltas(base, act_s),
        }
        bmap = rc2_probe.generate_button_map(findings)
        ctrls = {r["control"]: r for r in bmap["rules"]}
        self.assertIn("c1", ctrls)
        self.assertEqual(ctrls["c1"]["mask"], 16)
        self.assertIn("flight_mode", ctrls)
        self.assertEqual(ctrls["flight_mode"]["values"], {"0": "CINE", "2": "SPORT"})

    def test_default_dial_bindings_and_ops_challenges_endpoints(self):
        engine = rc2_compat.load_engine()
        cal = engine.rc2_joystick.load_calibration(Path("/nonexistent"))
        with tempfile.TemporaryDirectory() as tmp:
            features = rc2_features.RC2FeatureController(prefs_path=Path(tmp) / "prefs.json")
            self.assertEqual(
                features.dial_bindings,
                {
                    "dial_l_neg": "toggle_rth",
                    "dial_l_pos": "flight_pause",
                    "dial_r_neg": "toggle_record",
                    "dial_r_pos": "take_photo",
                },
            )
            self.assertEqual(features.dial_trigger_mode, "flick")
            state = bridge.BridgeState(
                engine=engine,
                cal=cal,
                nodes=["/dev/input/event99"],
                target_rate=100,
                throttle_half=False,
                config_path=Path(tmp) / "cal.json",
                features=features,
            )
            srv = server.start_web_server(state, "127.0.0.1", 0)
            try:
                code, res = self._post_json(
                    srv.url + "/api/rc2/control",
                    {
                        "action": "set_home",
                        "camera_mode": "VIDEO",
                        "photo_interval_s": 2,
                        "scenario": "VENTO_RTH",
                        "wind_level": 3,
                        "wind_dir_deg": 270,
                        "gnss_enabled": False,
                        "apas_enabled": False,
                        "failsafe_action": "LAND",
                        "battery_override_pct": 24,
                    },
                )
                self.assertEqual(code, 200)
                rc2 = res["rc2"]
                self.assertEqual(rc2["set_home_seq"], 1)
                self.assertEqual(rc2["camera_mode"], "VIDEO")
                self.assertEqual(rc2["photo_interval_s"], 2)
                self.assertEqual(rc2["scenario"], "VENTO_RTH")
                self.assertEqual(rc2["wind_level"], 3)
                self.assertEqual(rc2["wind_dir_deg"], 270.0)
                self.assertFalse(rc2["gnss_enabled"])
                self.assertFalse(rc2["apas_enabled"])
                self.assertEqual(rc2["failsafe_action"], "LAND")
                self.assertEqual(rc2["battery_override_pct"], 24.0)

                code_sig, res_sig = self._post_json(
                    srv.url + "/api/rc2/control",
                    {"action": "inject_signal_loss"},
                )
                self.assertEqual(code_sig, 200)
                self.assertEqual(res_sig["rc2"]["signal_loss_seq"], 1)

                for bad_payload in (
                    {"scenario": "UNKNOWN"},
                    {"wind_level": 7},
                    {"photo_interval_s": 10},
                    {"failsafe_action": "DROP"},
                    {"battery_override_pct": 150},
                    {"dial_trigger_mode": "invalid"},
                ):
                    bad_code, _ = self._post_json(srv.url + "/api/rc2/control", bad_payload)
                    self.assertEqual(bad_code, 400)

                ok_tm, res_tm = self._post_json(
                    srv.url + "/api/rc2/control",
                    {"dial_trigger_mode": "immediate"},
                )
                self.assertEqual(ok_tm, 200)
                self.assertEqual(res_tm["rc2"]["dial_trigger_mode"], "immediate")
            finally:
                srv.stop()

        parsed = rc2_probe.build_parser().parse_args(["--sim", "--passive-seconds", "1"])
        self.assertTrue(parsed.sim)
        self.assertEqual(parsed.passive_seconds, 1.0)

        live_args = rc2_probe.build_parser().parse_args(["--live-watch", "--seconds", "10", "--sim"])
        self.assertTrue(live_args.live_watch)
        self.assertEqual(live_args.seconds, 10.0)
        self.assertTrue(live_args.sim)

        normal_payload = bytes.fromhex("00000401000402000403000404000405000406")
        self.assertIsNone(rc2_probe.inspect_stick_reply_anomaly(normal_payload))

        status_anom = rc2_probe.inspect_stick_reply_anomaly(b"\x01" + normal_payload[1:])
        self.assertIsNotNone(status_anom)
        self.assertEqual(status_anom["reason"], "nonzero_status")

        len_anom = rc2_probe.inspect_stick_reply_anomaly(normal_payload + b"\xff")
        self.assertIsNotNone(len_anom)
        self.assertEqual(len_anom["reason"], "unexpected_length")

    def test_dial_flick_vs_hold_and_trigger_modes(self):
        ctrl = rc2_features.RC2FeatureController()
        neutral_axes = {"roll": 0.0, "pitch": 0.0, "throttle": -1.0, "yaw": 0.0}

        # 1) Default "flick" mode enables Home/Pause/Foto/REC immediately with RC 2 dials
        self.assertEqual(ctrl.dial_trigger_mode, "flick")
        ctrl.observe_sample(neutral_axes, [False, False, False, True], now=10.0)
        self.assertEqual(ctrl.photo_count, 0)
        ctrl.observe_sample(neutral_axes, [False, False, False, False], now=10.22)
        self.assertEqual(ctrl.photo_count, 1)
        self.assertEqual(ctrl.photo_seq, 1)

        # 2) Long hold (>= 0.45s) while zooming must NOT trigger accidental photo
        ctrl.observe_sample(neutral_axes, [False, False, False, True], now=20.0)
        ctrl.observe_sample(neutral_axes, [False, False, False, False], now=20.60)
        self.assertEqual(ctrl.photo_count, 1)

        # 3) Immediate mode fires right on press
        ctrl.apply_control({"dial_trigger_mode": "immediate"})
        ctrl.observe_sample(neutral_axes, [False, False, False, True], now=30.0)
        self.assertEqual(ctrl.photo_count, 2)
        ctrl.observe_sample(neutral_axes, [False, False, False, False], now=30.1)
        self.assertEqual(ctrl.photo_count, 2)

        # 4) Off mode keeps dials purely for gimbal/zoom (ignores dial extremes)
        ctrl.apply_control({"dial_trigger_mode": "off"})
        ctrl.observe_sample(neutral_axes, [False, False, False, True], now=40.0)
        ctrl.observe_sample(neutral_axes, [False, False, False, False], now=40.1)
        self.assertEqual(ctrl.photo_count, 2)

    def test_dual_dial_quick_menu_chord(self):
        ctrl = rc2_features.RC2FeatureController()
        neutral_axes = {"roll": 0.0, "pitch": 0.0, "throttle": -1.0, "yaw": 0.0}
        both_ext = [True, False, False, True]

        # Holding both dials starts progress without triggering single-dial RTH/Photo
        ctrl.observe_sample(neutral_axes, both_ext, now=50.0)
        self.assertEqual(ctrl.quick_menu_seq, 0)
        ctrl.observe_sample(neutral_axes, both_ext, now=50.25)
        self.assertGreater(ctrl.quick_menu_progress, 0.4)
        self.assertEqual(ctrl.quick_menu_seq, 0)

        # Holding >= 0.45s triggers Quick Menu once and stays latched
        ctrl.observe_sample(neutral_axes, both_ext, now=50.50)
        self.assertEqual(ctrl.quick_menu_seq, 1)
        ctrl.observe_sample(neutral_axes, both_ext, now=50.80)
        self.assertEqual(ctrl.quick_menu_seq, 1)

        # Releasing resets progress cleanly and must NOT trigger RTH or Photo
        ctrl.observe_sample(neutral_axes, [True, False, False, False], now=50.90)
        ctrl.observe_sample(neutral_axes, [False, False, False, False], now=51.00)
        self.assertEqual(ctrl.quick_menu_seq, 1)
        self.assertEqual(ctrl.quick_menu_progress, 0.0)
        self.assertEqual(ctrl.rth_seq, 0)
        self.assertEqual(ctrl.photo_count, 0)

        # Dual-dial chord works even when dial_trigger_mode is "off"
        ctrl.apply_control({"dial_trigger_mode": "off"})
        ctrl.observe_sample(neutral_axes, both_ext, now=60.0)
        ctrl.observe_sample(neutral_axes, both_ext, now=60.50)
        self.assertEqual(ctrl.quick_menu_seq, 2)


if __name__ == "__main__":
    unittest.main()
