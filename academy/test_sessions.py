"""Session lifecycle, ACK/result endpoints, idempotency, and SQLite migration tests (SESSION-EXP00-A)."""
import json
import sqlite3
import tempfile
import threading
import unittest
from pathlib import Path
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import ProxyHandler, Request, build_opener

from . import store
from .server import make_server


class SessionLifecycleTests(unittest.TestCase):
    def setUp(self):
        self.opener = build_opener(ProxyHandler({}))
        self.tmp = tempfile.TemporaryDirectory()
        self.db_path = Path(self.tmp.name) / "sessions.sqlite3"
        self.server = make_server(self.db_path, 0)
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

    def _post_action(self, action, **fields):
        body = {"csrf": self.server.token, "action": action, **fields}
        with self.opener.open(Request(self.base + "/action", data=urlencode(body).encode("utf-8")), timeout=3) as r:
            return r.status

    def _post_svc(self, path, payload, token=None):
        hdrs = {"Content-Type": "application/json"}
        if token is not None:
            hdrs["X-SIS-Service-Token"] = token
        req = Request(self.base + path, data=json.dumps(payload).encode("utf-8"), headers=hdrs)
        with self.opener.open(req, timeout=3) as r:
            return json.loads(r.read().decode("utf-8"))

    def test_sqlite_migration_from_legacy_db_and_idempotency(self):
        legacy_db = Path(self.tmp.name) / "legacy.sqlite3"
        with sqlite3.connect(legacy_db) as db:
            db.executescript(
                "CREATE TABLE courses(id INTEGER PRIMARY KEY, title TEXT UNIQUE);"
                "CREATE TABLE cohorts(id INTEGER PRIMARY KEY, course_id INTEGER, name TEXT);"
                "CREATE TABLE students(id INTEGER PRIMARY KEY, alias TEXT UNIQUE);"
                "CREATE TABLE modules(id INTEGER PRIMARY KEY, course_id INTEGER, title TEXT, scenario TEXT);"
                "CREATE TABLE enrollments(student_id INTEGER, course_id INTEGER, PRIMARY KEY(student_id, course_id));"
                "CREATE TABLE progress(student_id INTEGER, module_id INTEGER, PRIMARY KEY(student_id, module_id));"
                "CREATE TABLE assessments(id INTEGER PRIMARY KEY, student_id INTEGER, module_id INTEGER, status TEXT);"
                "CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL);"
                "INSERT INTO courses(id, title) VALUES (1, 'Curso Antigo');"
                "INSERT INTO students(id, alias) VALUES (1, 'Piloto Antigo');"
            )
        store.initialize(legacy_db)
        store.initialize(legacy_db)  # second run must stay clean
        cat = store.catalog(legacy_db)
        self.assertEqual(cat["schema_version"], 2)
        self.assertEqual(cat["courses"][0]["title"], "Curso Antigo")
        self.assertEqual(cat["students"][0]["alias"], "Piloto Antigo")

    def test_s01_s02_g04_ack_result_lifecycle_and_token_guard(self):
        # Service token must never leak in HTML or /health
        with self.opener.open(self.base + "/worlds", timeout=3) as r:
            worlds_html = r.read().decode("utf-8")
        self.assertNotIn(self.server.service_token, worlds_html)

        self._post_action("launch_experience", experience_id="ARENA-GAME-001", mode="game", next="/game")
        st = self._get_json("/api/flight-state")
        sid = st["session_id"]
        cid = st["command_id"]
        self.assertEqual(st["session_state"], "requested")

        # S01: missing or bad token -> 403
        for tok in (None, "wrong-token"):
            with self.assertRaises(HTTPError) as err:
                self._post_svc("/api/flight-ack", {"session_id": sid, "command_id": cid, "ack_state": "loaded"}, token=tok)
            with err.exception:
                self.assertEqual(err.exception.code, 403)

        # Valid lifecycle transitions: deferred -> loaded(ready) -> running -> completed
        r1 = self._post_svc("/api/flight-ack", {"session_id": sid, "command_id": cid, "ack_state": "deferred"}, token=self.server.service_token)
        self.assertEqual(r1["state"], "deferred")
        r2 = self._post_svc("/api/flight-ack", {"session_id": sid, "command_id": cid, "ack_state": "loaded"}, token=self.server.service_token)
        self.assertEqual(r2["state"], "ready")
        r3 = self._post_svc("/api/flight-ack", {"session_id": sid, "command_id": cid, "ack_state": "running"}, token=self.server.service_token)
        self.assertEqual(r3["state"], "running")

        # S02: reject path traversal in evidence
        with self.assertRaises(HTTPError) as err_ev:
            self._post_svc(
                "/api/flight-result",
                {
                    "session_id": sid,
                    "final_state": "completed",
                    "evidence": [{"kind": "photo", "rel_path": "../etc/passwd"}],
                },
                token=self.server.service_token,
            )
        with err_ev.exception:
            self.assertEqual(err_ev.exception.code, 400)

        # G04: post valid result twice -> idempotent single row in flight_results & game_scores
        res_payload = {
            "session_id": sid,
            "contract_version": 2,
            "flight_time_s": 42.5,
            "collisions": 0,
            "max_dist_m": 34.2,
            "max_alt_m": 9.8,
            "photo_count": 2,
            "final_state": "completed",
            "experience_id": "ARENA-GAME-001",
            "score": 1150,
            "medal": "OURO",
            "pilot_alias": "Piloto Teste",
            "objectives": {"checkpoints_done": 5, "checkpoints_total": 5},
            "evidence": [{"kind": "photo", "rel_path": f"sessions/{sid}/photo_001.png", "sha256": "a" * 64}],
        }
        res1 = self._post_svc("/api/flight-result", res_payload, token=self.server.service_token)
        self.assertTrue(res1["stored"])
        res2 = self._post_svc("/api/flight-result", res_payload, token=self.server.service_token)
        self.assertFalse(res2["stored"])
        self.assertEqual(res2["status"], "duplicate")

        sessions_api = self._get_json("/api/sessions")
        matching = [s for s in sessions_api["sessions"] if s["session_id"] == sid]
        self.assertEqual(len(matching), 1)
        self.assertEqual(matching[0]["state"], "completed")
        self.assertEqual(matching[0]["provenance"], "simulated")
        ranking = [g for g in sessions_api["ranking"] if g["session_id"] == sid]
        self.assertEqual(len(ranking), 1)
        self.assertEqual(ranking[0]["score"], 1150)

        # Export endpoint
        export_doc = self._get_json("/sessions.json")
        self.assertEqual(export_doc["provenance"], "simulated")
