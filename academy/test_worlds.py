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
        self.assertTrue(cat["worlds_by_id"]["PAMPA"]["playable"])
        self.assertTrue(cat["worlds_by_id"]["FARM"]["playable"])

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

        # Unimplemented / unknown worlds & experiences must return 400 and preserve current state
        for action, field, val in [
            ("launch_world", "world_id", "CAMPUS"),
            ("launch_world", "world_id", "NO_SUCH_WORLD"),
            ("launch_experience", "experience_id", "NO_SUCH_EXP"),
        ]:
            with self.assertRaises(HTTPError) as err:
                self._post(action, **{field: val})
            with err.exception:
                self.assertEqual(err.exception.code, 400)

        st3 = self._get_json("/api/flight-state")
        self.assertEqual(st3["command_id"], st2["command_id"])
        self.assertEqual(st3["world_id"], "ARENA")

    def test_arena_parameterized_experiences_and_validation(self):
        cat = worlds.load_catalog()
        arena = cat["worlds_by_id"]["ARENA"]
        self.assertEqual(arena["status"], "ready")
        self.assertIn("checkpoints", arena["capabilities"])

        expected_counts = {
            "LEGACY-GAME-001": 5,
            "ARENA-GAME-001": 5,
            "ARENA-GAME-002": 7,
            "ARENA-GAME-003": 5,
            "ARENA-COURSE-001": 4,
        }
        for eid, count in expected_counts.items():
            exp = cat["experiences_by_id"][eid]
            self.assertTrue(exp["playable"], eid)
            self.assertEqual(len(exp["checkpoints"]), count, eid)

        self.assertEqual(cat["experiences_by_id"]["ARENA-GAME-003"]["environment"]["wind_level"], 2)
        self.assertEqual(cat["experiences_by_id"]["ARENA-COURSE-001"]["duration_s"], 0)

        # Distinct checkpoint geometries across the 3 ARENA game circuits
        layouts = [
            tuple((tuple(cp["pos"]), cp["rot_y"], cp["radius"]) for cp in cat["experiences_by_id"][eid]["checkpoints"])
            for eid in ("ARENA-GAME-001", "ARENA-GAME-002", "ARENA-GAME-003")
        ]
        self.assertEqual(len(set(layouts)), 3)

        # Reject out-of-bounds checkpoint, invalid radius, and invalid wind_level
        base_w = {"schema_version": "1.0", "worlds": [dict(arena)]}
        good_exp = dict(cat["experiences_by_id"]["ARENA-GAME-001"])
        bad_oob = dict(good_exp, checkpoints=[{"pos": [95.0, 5.0, -10.0], "rot_y": 0.0, "radius": 2.4}])
        bad_rad = dict(good_exp, checkpoints=[{"pos": [0.0, 5.0, -10.0], "rot_y": 0.0, "radius": 0.6}])
        bad_wind = dict(good_exp, environment={"wind_level": 9, "gnss_enabled": True})
        for invalid_exp in (bad_oob, bad_rad, bad_wind):
            with self.assertRaises(ValueError):
                worlds.validate_catalog(base_w, {"schema_version": "1.0", "experiences": [invalid_exp]})

        # Launch parameterized ARENA experiences via HTTP and verify /game rendering
        for eid, exp_mode, exp_dur in [
            ("ARENA-GAME-001", "game", 120),
            ("ARENA-GAME-002", "game", 150),
            ("ARENA-GAME-003", "game", 150),
            ("ARENA-COURSE-001", "course", 0),
        ]:
            self._post("launch_experience", experience_id=eid, mode=exp_mode, next="/game")
            st = self._get_json("/api/flight-state")
            self.assertEqual(st["world_id"], "ARENA")
            self.assertEqual(st["experience_id"], eid)
            self.assertEqual(st["operation_mode"], exp_mode)
            self.assertEqual(st["game_time_limit_s"], exp_dur)

        with self.opener.open(self.base + "/game", timeout=3) as r:
            game_html = r.read().decode("utf-8")
        for eid in ("ARENA-GAME-001", "ARENA-GAME-002", "ARENA-GAME-003"):
            self.assertIn(eid, game_html)

    def test_pampa_world_and_demo_experience(self):
        cat = worlds.load_catalog()
        pampa = cat["worlds_by_id"]["PAMPA"]
        self.assertEqual(pampa["status"], "ready")
        self.assertIn("targets", pampa["capabilities"])
        self.assertIn("no_land_zones", pampa["capabilities"])

        self._post("launch_experience", experience_id="PAMPA-DEMO-001", mode="demo", next="/worlds")
        st = self._get_json("/api/flight-state")
        self.assertEqual(st["world_id"], "PAMPA")
        self.assertEqual(st["experience_id"], "PAMPA-DEMO-001")
        self.assertEqual(st["operation_mode"], "demo")

    def test_farm_world_and_nadir_experiences(self):
        cat = worlds.load_catalog()
        farm = cat["worlds_by_id"]["FARM"]
        self.assertEqual(farm["status"], "ready")
        self.assertIn("plots", farm["capabilities"])
        self.assertIn("nadir_capture", farm["capabilities"])
        self.assertEqual(len(farm["targets"]), 6)

        for eid, exp_mode, exp_scen in [
            ("FARM-DEMO-001", "demo", "LIVRE"),
            ("FARM-COURSE-001", "course", "INSPECAO_FOTO"),
        ]:
            self._post("launch_experience", experience_id=eid, mode=exp_mode, next="/worlds")
            st = self._get_json("/api/flight-state")
            self.assertEqual(st["world_id"], "FARM")
            self.assertEqual(st["experience_id"], eid)
            self.assertEqual(st["operation_mode"], exp_mode)
            self.assertEqual(st["scenario"], exp_scen)

        with self.opener.open(self.base + "/worlds", timeout=3) as r:
            worlds_html = r.read().decode("utf-8")
        for wid in ("LEGACY", "ARENA", "PAMPA", "FARM"):
            self.assertIn(wid, worlds_html)

    def test_pampa_and_farm_game_missions_and_ranking(self):
        cat = worlds.load_catalog()
        for eid in ("PAMPA-GAME-001", "FARM-GAME-001"):
            self.assertTrue(cat["experiences_by_id"][eid]["playable"], eid)

        # Synthetic planned / unsatisfied capability experience must stay unplayable
        planned_exp = dict(cat["experiences_by_id"]["PAMPA-GAME-001"], status="planned")
        synth = worlds.validate_catalog(
            {"schema_version": "1.0", "worlds": [dict(cat["worlds_by_id"]["PAMPA"])]},
            {"schema_version": "1.0", "experiences": [planned_exp]},
        )
        self.assertFalse(synth["experiences_by_id"]["PAMPA-GAME-001"]["playable"])

        # Launch PAMPA-GAME-001 and FARM-GAME-001 with opt-in pilot alias
        self._post("launch_experience", experience_id="PAMPA-GAME-001", mode="game", pilot_alias="Piloto Pampa", next="/game")
        st_p = self._get_json("/api/flight-state")
        self.assertEqual(st_p["world_id"], "PAMPA")
        self.assertEqual(st_p["experience_id"], "PAMPA-GAME-001")
        self.assertEqual(st_p["student_alias"], "Piloto Pampa")

        self._post("launch_experience", experience_id="FARM-GAME-001", mode="game", pilot_alias="Piloto Fazenda", next="/game")
        st_f = self._get_json("/api/flight-state")
        self.assertEqual(st_f["world_id"], "FARM")
        self.assertEqual(st_f["experience_id"], "FARM-GAME-001")

        # Post completed results for both distinct experiences -> grouped separately in ranking
        for sid, eid, alias, pts in [
            (st_p["session_id"], "PAMPA-GAME-001", "Piloto Pampa", 1000),
            (st_f["session_id"], "FARM-GAME-001", "Piloto Fazenda", 750),
        ]:
            req = Request(
                self.base + "/api/flight-result",
                data=json.dumps({
                    "session_id": sid,
                    "final_state": "completed",
                    "flight_time_s": 55.0,
                    "experience_id": eid,
                    "pilot_alias": alias,
                    "score": pts,
                    "medal": "OURO" if pts == 1000 else "PRATA",
                }).encode("utf-8"),
                headers={"Content-Type": "application/json", "X-SIS-Service-Token": self.server.service_token},
            )
            with self.opener.open(req, timeout=3) as r:
                self.assertEqual(json.loads(r.read().decode("utf-8"))["status"], "ok")

        with self.opener.open(self.base + "/game", timeout=3) as r:
            game_html = r.read().decode("utf-8")
        self.assertIn("PAMPA-GAME-001", game_html)
        self.assertIn("FARM-GAME-001", game_html)
        self.assertIn("Ranking local por experiência e revisão", game_html)
        self.assertIn("Piloto Pampa", game_html)
        self.assertIn("Piloto Fazenda", game_html)
