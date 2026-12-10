"""Integration checks for the unified SIS-SIMULATOR checkout (INTEGRATION-EXP00-A)."""
import json
import tempfile
import threading
import unittest
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import ProxyHandler, Request, build_opener

from .server import make_server

ROOT = Path(__file__).resolve().parent.parent


class IntegrationTest(unittest.TestCase):
    def setUp(self):
        self.opener = build_opener(ProxyHandler({}))
        self.tmp = tempfile.TemporaryDirectory()
        self.db_path = Path(self.tmp.name) / "integration.sqlite3"
        self.server = make_server(self.db_path, 0, initial_mode="demo")
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.base = f"http://127.0.0.1:{self.server.server_port}"

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join()
        self.tmp.cleanup()

    def _get_json(self, path):
        with self.opener.open(self.base + path, timeout=3) as resp:
            return json.loads(resp.read().decode("utf-8"))

    def _post_action(self, action, **fields):
        payload = {"csrf": self.server.token, "action": action, **fields}
        with self.opener.open(
            Request(self.base + "/action", data=urlencode(payload).encode("utf-8")),
            timeout=3,
        ) as resp:
            return resp.status

    def test_unified_checkout_layout(self):
        expected = [
            "academy/server.py",
            "academy/store.py",
            "academy/telemetry.py",
            "flight_lab/main.gd",
            "flight_lab/academy_sync.gd",
            "flight_lab/game_mode.gd",
            "flight_lab/sound_fx.gd",
            "flight_lab/ops_systems.gd",
            "flight_lab/world_loader.gd",
            "flight_lab/worlds/legacy/world.gd",
            "flight_lab/worlds/arena/world.gd",
            "flight_lab/worlds/pampa/world.gd",
            "flight_lab/worlds/farm/world.gd",
            "flight_lab/onboard_camera.gd",
            "flight_lab/mission_runtime.gd",
            "flight_lab/catalog/worlds.json",
            "flight_lab/catalog/experiences.json",
            "gui/server.py",
            "tools/sis-simulator",
        ]
        for rel in expected:
            self.assertTrue((ROOT / rel).is_file(), f"Missing expected unified file: {rel}")

    def test_loopback_roundtrip_modes_telemetry_and_copilot(self):
        health = self._get_json("/health")
        self.assertEqual(health["version"], "GAME-EXP01-A")
        self.assertEqual(health["contract_version"], 2)
        self.assertTrue(health["flight_sync"])
        self.assertTrue(health["copilot"])
        self.assertFalse(health["identity"])

        fstate = self._get_json("/api/flight-state")
        self.assertEqual(fstate["operation_mode"], "demo")
        self.assertEqual(fstate["scenario"], "INSPECAO_FOTO")
        last_seq = fstate["command_seq"]

        # Simulate Flight Lab 5 Hz telemetry push to Academy
        tel_req = Request(
            self.base + "/api/telemetry",
            data=json.dumps({
                "pos_x": 3.5,
                "pos_z": -12.0,
                "alt_m": 8.0,
                "speed_ms": 2.4,
                "armed": True,
                "airborne": True,
                "scenario": "INSPECAO_FOTO",
            }).encode("utf-8"),
            headers={"Content-Type": "application/json"},
        )
        with self.opener.open(tel_req, timeout=3) as resp:
            self.assertEqual(json.loads(resp.read().decode("utf-8"))["status"], "ok")

        tel = self._get_json("/api/telemetry")
        self.assertTrue(tel["online"])
        self.assertEqual(len(tel["trail"]), 1)
        self.assertEqual(tel["latest"]["alt_m"], 8.0)

        # Cycle remaining operation modes and launch_mission + copilot_cmd
        for mode_name, expected_scen in [("course", "LIVRE"), ("game", "INSPECAO_FOTO"), ("local", "LIVRE")]:
            self._post_action("set_mode", mode=mode_name, next="/")
            st = self._get_json("/api/flight-state")
            self.assertEqual(st["operation_mode"], mode_name)
            self.assertEqual(st["scenario"], expected_scen)
            self.assertGreater(st["command_seq"], last_seq)
            last_seq = st["command_seq"]

        self._post_action("launch_mission", mode="game", scenario="VENTO_RTH", next="/game")
        game_st = self._get_json("/api/flight-state")
        self.assertEqual(game_st["operation_mode"], "game")
        self.assertEqual(game_st["scenario"], "VENTO_RTH")
        self.assertGreater(game_st["command_seq"], last_seq)

        self._post_action("copilot_cmd", kind="callout", message="Check RTH 20m", next="/copilot")
        cp_st = self._get_json("/api/flight-state")
        self.assertEqual(cp_st["copilot"]["kind"], "callout")
        self.assertEqual(cp_st["copilot"]["message"], "Check RTH 20m")
        self.assertEqual(cp_st["copilot"]["seq"], 1)
