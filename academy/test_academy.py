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


class AcademyTest(unittest.TestCase):
    def setUp(self):
        self.opener = build_opener(ProxyHandler({}))
        self.tmp = tempfile.TemporaryDirectory()
        self.path = Path(self.tmp.name) / "academy.sqlite3"
        self.server = make_server(self.path, 0)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.base = f"http://127.0.0.1:{self.server.server_port}"

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join()
        self.tmp.cleanup()

    def get(self, path):
        with self.opener.open(self.base + path, timeout=3) as r:
            return r.read().decode()

    def get_with_headers(self, path):
        with self.opener.open(self.base + path, timeout=3) as r:
            return r.status, dict(r.headers), r.read().decode()

    def post(self, action, **fields):
        body = {"csrf": self.server.token, "action": action, **fields}
        with self.opener.open(Request(self.base + "/action", data=urlencode(body).encode()), timeout=3) as r:
            return r.read().decode()

    def test_workflow(self):
        self.assertIn("local-demo", self.get("/health"))
        self.assertIn("sem autenticação", self.get("/"))
        self.post("course", title="Voo <teste>")
        self.post("student", alias="Aluno 001")
        self.post("module", course=1, title="Retorno", scenario="VENTO_RTH")
        self.post("enroll", student=1, course=1)
        self.assertIn("Voo &lt;teste&gt;", self.get("/student?id=1"))
        self.assertIn("0/1 módulos", self.get("/student?id=1"))
        self.post("complete", student=1, module=1)
        self.post("complete", student=1, module=1)
        self.assertIn("1/1 módulos", self.get("/student?id=1"))
        self.assertEqual(len(store.catalog(self.path)["progress"]), 1)
        store.initialize(self.path)
        self.assertEqual(len(store.catalog(self.path)["courses"]), 1)

    def test_unenrolled(self):
        self.post("course", title="Curso")
        self.post("student", alias="A")
        self.post("module", course=1, title="Módulo", scenario="LIVRE")
        with self.assertRaises(HTTPError) as error:
            self.post("complete", student=1, module=1)
        with error.exception:
            self.assertEqual(error.exception.code, 400)

    def test_bad_scenario(self):
        self.post("course", title="Curso")
        with self.assertRaises(HTTPError) as error:
            self.post("module", course=1, title="M", scenario="fake")
        with error.exception:
            self.assertEqual(error.exception.code, 400)

    def test_csrf_and_host(self):
        with self.assertRaises(HTTPError) as error:
            self.post("course", title="C", csrf="bad")
        with error.exception:
            self.assertEqual(error.exception.code, 403)
        with self.assertRaises(HTTPError) as error:
            self.opener.open(Request(self.base + "/", headers={"Host": "example.org"}), timeout=3)
        with error.exception:
            self.assertEqual(error.exception.code, 403)

    def test_duplicate(self):
        self.post("course", title="Curso")
        with self.assertRaises(HTTPError) as err_course:
            self.post("course", title="Curso")
        with err_course.exception:
            self.assertEqual(err_course.exception.code, 400)
        self.post("student", alias="A")
        self.post("enroll", student=1, course=1)
        with self.assertRaises(HTTPError) as error:
            self.post("enroll", student=1, course=1)
        with error.exception:
            self.assertEqual(error.exception.code, 400)

    def test_cross_origin(self):
        data = urlencode({"csrf": self.server.token, "action": "course", "title": "C"}).encode()
        with self.assertRaises(HTTPError) as error:
            self.opener.open(Request(self.base + "/action", data=data, headers={"Origin": "https://example.org"}), timeout=3)
        with error.exception:
            self.assertEqual(error.exception.code, 403)

    def test_exp00b_routes_and_csp_headers(self):
        status, headers, health_raw = self.get_with_headers("/health")
        self.assertEqual(status, 200)
        health = json.loads(health_raw)
        self.assertEqual(health["version"], "SESSION-EXP00-A")
        self.assertEqual(health["contract_version"], 2)
        self.assertTrue(health["flight_sync"])
        self.assertTrue(health["copilot"])
        self.assertIn("default-src 'none'", headers.get("Content-Security-Policy", ""))

        for route, marker in [
            ("/academy.css", "--sidebar"),
            ("/copilot.js", "/api/telemetry"),
            ("/api/worlds", "LEGACY"),
            ("/", "Ambiente de formação"),
            ("/admin", "Registros locais"),
            ("/courses", "Cursos e módulos"),
            ("/cohorts", "Nova turma"),
            ("/student", "Área do aluno"),
            ("/worlds", "Biblioteca de Mundos"),
            ("/missions", "INSPECAO_FOTO"),
            ("/game", "Arena Game 3D"),
            ("/copilot", "Mapa tático de deslocamento 2D"),
            ("/assessments", "Registrar observação manual"),
            ("/reports", "Exportação e impressão local"),
            ("/reports.csv", "student_alias,course_title"),
        ]:
            code, _, body = self.get_with_headers(route)
            self.assertEqual(code, 200, route)
            self.assertIn(marker, body, route)

    def test_cohorts_assessments_uncomplete_and_csv_sanitization(self):
        self.post("course", title="Operação <SISTER>", description="Curso <script>", level="Avançado", workload_hours=16)
        self.post("cohort", course=1, name="Turma 2026-A", period="2026.1", instructor="Instrutor X", status="Ativa")
        self.post("student", alias="=CMD()")
        self.post("module", course=1, title="Vento", scenario="VENTO_RTH", objective="Manter altitude")
        self.post("enroll", student=1, course=1, cohort=1)

        cohorts_html = self.get("/cohorts")
        self.assertIn("Turma 2026-A", cohorts_html)
        self.assertIn("=CMD()", cohorts_html)
        courses_html = self.get("/courses")
        self.assertIn("&lt;script&gt;", courses_html)

        self.post("complete", student=1, module=1)
        self.assertEqual(len(store.catalog(self.path)["progress"]), 1)
        self.post("uncomplete", student=1, module=1)
        self.assertEqual(len(store.catalog(self.path)["progress"]), 0)

        self.post("assessment", student=1, module=1, status="Aprovado (manual)", note="Bom pouso", evaluator="Instrutor X")
        assess_html = self.get("/assessments")
        self.assertIn("Aprovado (manual)", assess_html)
        self.assertIn("Bom pouso", assess_html)

        # Unenrolled assessment or invalid status must return 400
        self.post("student", alias="Piloto Sem Matricula")
        with self.assertRaises(HTTPError) as err_un:
            self.post("assessment", student=2, module=1, status="Aprovado (manual)")
        with err_un.exception:
            self.assertEqual(err_un.exception.code, 400)

        with self.assertRaises(HTTPError) as err_st:
            self.post("assessment", student=1, module=1, status="Invalido")
        with err_st.exception:
            self.assertEqual(err_st.exception.code, 400)

        csv_out = self.get("/reports.csv")
        self.assertIn("'=CMD()", csv_out)
        self.assertIn("Turma 2026-A", csv_out)

    def test_seed_demo_idempotent_and_exp00a_migration(self):
        self.post("seed_demo")
        first = store.catalog(self.path)["summary"]["counts"]
        self.assertEqual(first["courses"], 3)
        self.assertEqual(first["cohorts"], 2)
        self.assertEqual(first["students"], 6)
        self.assertEqual(first["modules"], 8)

        self.post("seed_demo")
        second = store.catalog(self.path)["summary"]["counts"]
        self.assertEqual(first, second)

        # Simulate legacy ACADEMY-EXP00-A database and migrate non-destructively
        legacy_path = Path(self.tmp.name) / "legacy.sqlite3"
        conn = sqlite3.connect(legacy_path)
        conn.executescript(
            """
            CREATE TABLE courses(id INTEGER PRIMARY KEY, title TEXT NOT NULL UNIQUE);
            CREATE TABLE students(id INTEGER PRIMARY KEY, alias TEXT NOT NULL UNIQUE);
            CREATE TABLE modules(id INTEGER PRIMARY KEY, course_id INTEGER NOT NULL, title TEXT NOT NULL, scenario TEXT NOT NULL);
            CREATE TABLE enrollments(student_id INTEGER NOT NULL, course_id INTEGER NOT NULL, PRIMARY KEY(student_id, course_id));
            CREATE TABLE progress(student_id INTEGER NOT NULL, module_id INTEGER NOT NULL, recorded_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP, PRIMARY KEY(student_id, module_id));
            INSERT INTO courses(id, title) VALUES (1, 'Curso Legado');
            INSERT INTO students(id, alias) VALUES (1, 'Aluno Legado');
            INSERT INTO modules(id, course_id, title, scenario) VALUES (1, 1, 'Mod Legado', 'LIVRE');
            INSERT INTO enrollments(student_id, course_id) VALUES (1, 1);
            """
        )
        conn.commit()
        conn.close()

        store.initialize(legacy_path)
        migrated = store.catalog(legacy_path)
        self.assertEqual(migrated["courses"][0]["title"], "Curso Legado")
        self.assertEqual(migrated["courses"][0]["workload_hours"], 8)
        store.apply(legacy_path, "cohort", {"course": "1", "name": "Turma Migrada"})
        self.assertEqual(len(store.catalog(legacy_path)["cohorts"]), 1)

    def test_firefox_origin_null_and_operation_modes(self):
        status, headers, health_raw = self.get_with_headers("/")
        self.assertEqual(status, 200)
        self.assertEqual(headers.get("Referrer-Policy"), "same-origin")
        self.assertIn("Modo de operação", health_raw)

        # Origin: null without Sec-Fetch-Site: same-origin must remain 403
        data = urlencode({"csrf": self.server.token, "action": "seed_demo"}).encode()
        with self.assertRaises(HTTPError) as err_null:
            self.opener.open(Request(self.base + "/action", data=data, headers={"Origin": "null"}), timeout=3)
        with err_null.exception:
            self.assertEqual(err_null.exception.code, 403)

        # Origin: null WITH Sec-Fetch-Site: same-origin (Firefox with no-referrer/POST) succeeds
        mode_data = urlencode({"csrf": self.server.token, "action": "set_mode", "mode": "demo", "next": "/"}).encode()
        req = Request(
            self.base + "/action",
            data=mode_data,
            headers={"Origin": "null", "Sec-Fetch-Site": "same-origin"},
        )
        with self.opener.open(req, timeout=3) as resp:
            page = resp.read().decode()
        self.assertIn("Modo: Demonstração", page)

        health = json.loads(self.get("/health"))
        self.assertEqual(health["operation_mode"], "demo")
        self.assertEqual(store.catalog(self.path)["summary"]["counts"]["courses"], 3)

        # Custom record followed by reset_demo restores exact demo dataset
        self.post("course", title="Curso Temporário")
        self.assertEqual(store.catalog(self.path)["summary"]["counts"]["courses"], 4)
        self.post("reset_demo", next="/admin")
        self.assertEqual(store.catalog(self.path)["summary"]["counts"]["courses"], 3)

        # clear_local empties tables and switches back to local mode
        self.post("clear_local", next="/admin")
        cleared = store.catalog(self.path)
        self.assertEqual(cleared["mode"], "local")
        self.assertEqual(cleared["summary"]["counts"]["courses"], 0)
        self.assertEqual(cleared["summary"]["counts"]["students"], 0)

    def test_initial_mode_demo_server(self):
        demo_db = Path(self.tmp.name) / "demo_boot.sqlite3"
        srv = make_server(demo_db, 0, initial_mode="demo")
        th = threading.Thread(target=srv.serve_forever, daemon=True)
        th.start()
        try:
            with self.opener.open(f"http://127.0.0.1:{srv.server_port}/health", timeout=3) as r:
                health = json.loads(r.read().decode())
            self.assertEqual(health["operation_mode"], "demo")
            self.assertEqual(store.catalog(demo_db)["summary"]["counts"]["courses"], 3)
        finally:
            srv.shutdown()
            srv.server_close()
            th.join()

    def test_flight_state_api_and_launch_mission(self):
        initial = json.loads(self.get("/api/flight-state"))
        self.assertEqual(initial["version"], "SESSION-EXP00-A")
        self.assertEqual(initial["contract_version"], 2)
        self.assertEqual(initial["scenario"], "LIVRE")
        self.assertEqual(initial["operation_mode"], "local")
        seq0 = initial["command_seq"]

        self.post("set_mode", mode="demo", next="/")
        demo_state = json.loads(self.get("/api/flight-state"))
        self.assertEqual(demo_state["operation_mode"], "demo")
        self.assertEqual(demo_state["operation_mode_label"], "DEMONSTRAÇÃO")
        self.assertEqual(demo_state["scenario"], "INSPECAO_FOTO")
        self.assertGreater(demo_state["command_seq"], seq0)
        seq1 = demo_state["command_seq"]

        self.post("set_mode", mode="course", next="/")
        course_state = json.loads(self.get("/api/flight-state"))
        self.assertEqual(course_state["operation_mode"], "course")
        self.assertEqual(course_state["operation_mode_label"], "CURSO")
        self.assertEqual(course_state["course_title"], "Operação de drones")
        self.assertEqual(course_state["student_alias"], "Piloto Demo 01")
        self.assertGreater(course_state["command_seq"], seq1)

        self.post("set_mode", mode="game", next="/game")
        game_state = json.loads(self.get("/api/flight-state"))
        self.assertEqual(game_state["operation_mode"], "game")
        self.assertEqual(game_state["operation_mode_label"], "GAME")
        self.assertEqual(game_state["game_time_limit_s"], 120)
        self.assertGreater(game_state["command_seq"], course_state["command_seq"])

        self.post("launch_mission", mode="game", scenario="FALHA_GNSS", next="/game")
        game_gnss = json.loads(self.get("/api/flight-state"))
        self.assertEqual(game_gnss["operation_mode"], "game")
        self.assertEqual(game_gnss["scenario"], "FALHA_GNSS")
        self.assertEqual(game_gnss["course_title"], "Arena Game SISTER")

        self.post("launch_mission", mode="course", scenario="VENTO_RTH", module=3, student=1, next="/missions")
        launched = json.loads(self.get("/api/flight-state"))
        self.assertEqual(launched["operation_mode"], "course")
        self.assertEqual(launched["scenario"], "VENTO_RTH")
        self.assertGreater(launched["command_seq"], game_gnss["command_seq"])
        self.assertEqual(launched["student_alias"], "Piloto Demo 01")
        self.assertEqual(launched["course_title"], "Operação de drones")
        self.assertIn("RTH", launched["mission_title"])

        with self.assertRaises(HTTPError) as err_bad:
            self.post("launch_mission", scenario="INVALIDO")
        with err_bad.exception:
            self.assertEqual(err_bad.exception.code, 400)

        self.post("set_mode", mode="local", next="/")
        local_state = json.loads(self.get("/api/flight-state"))
        self.assertEqual(local_state["operation_mode"], "local")
        self.assertEqual(local_state["operation_mode_label"], "LOCAL")
        self.assertEqual(local_state["scenario"], "LIVRE")
        self.assertGreater(local_state["command_seq"], launched["command_seq"])

    def test_copilot_telemetry_and_remote_commands(self):
        initial_tel = json.loads(self.get("/api/telemetry"))
        self.assertFalse(initial_tel["online"])
        self.assertEqual(initial_tel["trail"], [])

        def post_tel(payload, headers=None):
            hdrs = {"Content-Type": "application/json", **(headers or {})}
            req = Request(self.base + "/api/telemetry", data=json.dumps(payload).encode("utf-8"), headers=hdrs)
            with self.opener.open(req, timeout=3) as r:
                return json.loads(r.read().decode())

        with self.assertRaises(HTTPError) as err_origin:
            post_tel({"pos_x": 1.0}, headers={"Origin": "https://evil.example"})
        with err_origin.exception:
            self.assertEqual(err_origin.exception.code, 403)

        self.assertEqual(
            post_tel({"pos_x": 0.0, "pos_z": 0.0, "alt_m": 4.2, "armed": True, "scenario": "INSPECAO_FOTO"})["status"],
            "ok",
        )
        self.assertEqual(
            post_tel({"pos_x": 2.5, "pos_z": -8.0, "alt_m": 6.5, "armed": True, "photo_count": 1, "scenario": "INSPECAO_FOTO"})["status"],
            "ok",
        )

        snap = json.loads(self.get("/api/telemetry"))
        self.assertTrue(snap["online"])
        self.assertEqual(len(snap["trail"]), 2)
        self.assertEqual(snap["latest"]["alt_m"], 6.5)
        self.assertEqual(snap["latest"]["photo_count"], 1)

        self.post("copilot_cmd", kind="callout", message="Suba para 18m", next="/copilot")
        fs1 = json.loads(self.get("/api/flight-state"))
        self.assertEqual(fs1["copilot"]["kind"], "callout")
        self.assertEqual(fs1["copilot"]["message"], "Suba para 18m")
        self.assertEqual(fs1["copilot"]["seq"], 1)

        self.post("copilot_cmd", kind="wind", value="3", next="/copilot")
        fs2 = json.loads(self.get("/api/flight-state"))
        self.assertEqual(fs2["copilot"]["kind"], "wind")
        self.assertEqual(fs2["copilot"]["value"], 3)
        self.assertEqual(fs2["copilot"]["seq"], 2)

        self.post("copilot_cmd", kind="clear_trail", next="/copilot")
        cleared_snap = json.loads(self.get("/api/telemetry"))
        self.assertEqual(cleared_snap["trail"], [])

        with self.assertRaises(HTTPError) as err_kind:
            self.post("copilot_cmd", kind="invalido", next="/copilot")
        with err_kind.exception:
            self.assertEqual(err_kind.exception.code, 400)
