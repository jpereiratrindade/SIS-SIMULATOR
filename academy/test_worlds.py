"""Catalog validation and contract v2 tests for WORLDS-EXP00-A."""
import json
import math
import tempfile
import threading
import unittest
import uuid
from pathlib import Path
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import ProxyHandler, Request, build_opener

from . import worlds
from .server import make_server


class WorldsCatalogAndContractTest(unittest.TestCase):
    def setUp(self):
        self.opener = build_opener(ProxyHandler({}))
        self.tmp = tempfile.TemporaryDirectory()
        self.path = Path(self.tmp.name) / "worlds.sqlite3"
        self.server = make_server(self.path, 0)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.base = f"http://127.0.0.1:{self.server.server_port}"

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join()
        self.tmp.cleanup()

    def _get_json(self, path):
        with self.opener.open(self.base + path, timeout=3) as r:
            return json.loads(r.read().decode("utf-8"))

    def _post(self, action, **fields):
        body = {"csrf": self.server.token, "action": action, **fields}
        with self.opener.open(Request(self.base + "/action", data=urlencode(body).encode("utf-8")), timeout=3) as r:
            return r.status

    def test_w01_catalog_load_and_reject_invalid_schemas(self):
        cat = worlds.load_catalog()
        self.assertEqual(cat["schema_version"], "1.0")
        w_ids = [w["world_id"] for w in cat["worlds"]]
        self.assertEqual(w_ids, ["LEGACY", "ARENA", "PAMPA", "FARM"])
        self.assertTrue(cat["worlds_by_id"]["LEGACY"]["playable"])
        self.assertTrue(cat["worlds_by_id"]["ARENA"]["playable"])
        self.assertFalse(cat["worlds_by_id"]["PAMPA"]["playable"])
        self.assertFalse(cat["worlds_by_id"]["FARM"]["playable"])

        # Reject traversal path
        bad_w = {"schema_version": "1.0", "worlds": [dict(cat["worlds"][0], implementation="res://worlds/../secret.gd")]}
        bad_e = {"schema_version": "1.0", "experiences": [dict(cat["experiences"][0])]}
        with self.assertRaises(ValueError):
            worlds.validate_catalog(bad_w, bad_e)

        # Reject scenario ID used as world_id
        bad_w2 = {"schema_version": "1.0", "worlds": [dict(cat["worlds"][0], world_id="LIVRE")]}
        with self.assertRaises(ValueError):
            worlds.validate_catalog(bad_w2, bad_e)

        # Reject non-finite bounds
        bad_bounds = dict(cat["worlds"][0], bounds_m={"min": [0.0, 0.0, 0.0], "max": [math.inf, 10.0, 10.0]})
        with self.assertRaises(ValueError):
            worlds.validate_catalog({"schema_version": "1.0", "worlds": [bad_bounds]}, bad_e)

        # Reject unknown world_id in experience
        bad_exp = dict(cat["experiences"][0], world_id="MARS")
        with self.assertRaises(ValueError):
            worlds.validate_catalog({"schema_version": "1.0", "worlds": [dict(cat["worlds"][0])]}, {"schema_version": "1.0", "experiences": [bad_exp]})

    def test_w05_c01_c02_worlds_api_and_contract_v2(self):
        api_cat = self._get_json("/api/worlds")
        self.assertIn("LEGACY", api_cat["worlds_by_id"])
        self.assertIn("ARENA", api_cat["worlds_by_id"])

        # Initial legacy state includes both legacy and v2 contract keys
        st0 = self._get_json("/api/flight-state")
        for key in ("status", "version", "operation_mode", "operation_mode_label", "command_seq", "scenario", "mission_title", "mission_goal", "game_time_limit_s"):
            self.assertIn(key, st0)
        self.assertEqual(st0["contract_version"], 2)
        self.assertEqual(st0["world_id"], "LEGACY")

        # Launch playable ARENA world -> valid UUID command_id & session_id
        self._post("launch_world", world_id="ARENA", scenario="LIVRE", next="/worlds")
        st1 = self._get_json("/api/flight-state")
        self.assertEqual(st1["world_id"], "ARENA")
        self.assertEqual(st1["world_revision"], 1)
        self.assertEqual(st1["session_state"], "requested")
        self.assertEqual(uuid.UUID(st1["command_id"]).version, 4)
        self.assertEqual(uuid.UUID(st1["session_id"]).version, 4)

        # Launch playable experience ARENA-DEMO-001
        self._post("launch_experience", experience_id="ARENA-DEMO-001", next="/worlds")
        st2 = self._get_json("/api/flight-state")
        self.assertEqual(st2["experience_id"], "ARENA-DEMO-001")
        self.assertEqual(st2["world_id"], "ARENA")
        self.assertEqual(st2["operation_mode"], "demo")
        self.assertNotEqual(st2["command_id"], st1["command_id"])

        # Planned / unknown worlds & experiences must return 400 and preserve current state
        for action, field, val in [
            ("launch_world", "world_id", "PAMPA"),
            ("launch_world", "world_id", "NO_SUCH_WORLD"),
            ("launch_experience", "experience_id", "PAMPA-GAME-001"),
            ("launch_experience", "experience_id", "NO_SUCH_EXP"),
        ]:
            with self.assertRaises(HTTPError) as err:
                self._post(action, **{field: val})
            with err.exception:
                self.assertEqual(err.exception.code, 400)

        st3 = self._get_json("/api/flight-state")
        self.assertEqual(st3["command_id"], st2["command_id"])
        self.assertEqual(st3["world_id"], "ARENA")
