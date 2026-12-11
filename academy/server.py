"""Loopback-only experimental Academy web portal (ACADEMY-EXP00-B), standard library only."""
import argparse
import json
import os
import re
import secrets
import sqlite3
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

from . import assets, rooms, store, telemetry, views, worlds

MONITOR = "http://127.0.0.1:8795/"
_ALLOWED_NEXT = {"/", "/admin", "/courses", "/cohorts", "/student", "/worlds", "/missions", "/game", "/copilot", "/assessments", "/reports"}
_STUDENT_NEXT_RE = re.compile(r"^/student\?id=[1-9][0-9]*$")
_COPILOT_ROOM_RE = re.compile(r"^/copilot\?room=[A-Z0-9]{4,10}$")


def _safe_redirect(action, fields):
    raw_next = str(fields.get("next") or "").strip()
    if raw_next in _ALLOWED_NEXT or _STUDENT_NEXT_RE.match(raw_next) or _COPILOT_ROOM_RE.match(raw_next):
        return raw_next
    if action in ("complete", "uncomplete") and "student" in fields:
        return f'/student?id={int(fields["student"])}'
    return "/admin"


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def send(self, code, body, mime="text/html; charset=utf-8", extra_headers=None):
        data = body.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", mime)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "same-origin")
        self.send_header(
            "Content-Security-Policy",
            "default-src 'none'; style-src 'self'; script-src 'self'; connect-src 'self'; img-src 'self' data:; form-action 'self'; frame-ancestors 'none'; base-uri 'none'",
        )
        if extra_headers:
            for k, v in extra_headers.items():
                self.send_header(k, v)
        self.end_headers()
        self.wfile.write(data)

    def allowed(self):
        host = self.headers.get("Host") or ""
        bind = getattr(self.server, "bind_host", "127.0.0.1")
        if bind == "127.0.0.1":
            return host in {
                f"127.0.0.1:{self.server.server_port}",
                f"localhost:{self.server.server_port}",
            }
        return bool(host) and not any(ch.isspace() for ch in host) and host.endswith(f":{self.server.server_port}")

    def _origin_ok(self):
        origin = self.headers.get("Origin")
        expected_origin = f'http://{self.headers.get("Host")}'
        if origin and origin != expected_origin:
            fetch_site = (self.headers.get("Sec-Fetch-Site") or "").lower()
            return origin == "null" and fetch_site == "same-origin"
        return True

    def do_GET(self):
        if not self.allowed():
            return self.send(403, "Host inválido.", "text/plain; charset=utf-8")
        url = urlsplit(self.path)
        path = url.path

        if path == "/academy.css":
            return self.send(200, assets.CSS, "text/css; charset=utf-8")
        if path == "/copilot.js":
            return self.send(200, assets.COPILOT_JS, "application/javascript; charset=utf-8")
        if path == "/api/flight-state":
            fstate = store.get_flight_state(self.server.db_path)
            fstate["copilot"] = self.server.telemetry.latest_copilot()
            return self.send(200, json.dumps(fstate), "application/json")
        if path == "/api/rooms":
            return self.send(200, json.dumps({"status": "ok", "rooms": self.server.rooms.list_rooms()}), "application/json")
        if path.startswith("/api/rooms/"):
            rc = path[len("/api/rooms/"):].strip("/").upper()
            fstate = store.get_flight_state(self.server.db_path)
            rsnap = self.server.rooms.room_snapshot(rc, fstate)
            if rsnap is None:
                return self.send(404, '{"status":"error","error":"room not found"}', "application/json")
            rsnap["rooms"] = self.server.rooms.list_rooms()
            return self.send(200, json.dumps(rsnap), "application/json")
        if path == "/api/telemetry":
            fstate = store.get_flight_state(self.server.db_path)
            room_q = (parse_qs(url.query).get("room", [""])[0] or "").strip().upper()
            if room_q:
                rsnap = self.server.rooms.room_snapshot(room_q, fstate)
                if rsnap is None:
                    return self.send(404, '{"status":"error","error":"room not found"}', "application/json")
                rsnap["rooms"] = self.server.rooms.list_rooms()
                return self.send(200, json.dumps(rsnap), "application/json")
            snap = self.server.telemetry.snapshot(fstate)
            snap["rooms"] = self.server.rooms.list_rooms()
            return self.send(200, json.dumps(snap), "application/json")
        if path == "/api/worlds":
            return self.send(200, json.dumps(worlds.load_catalog()), "application/json")
        if path == "/api/sessions":
            payload = {
                "status": "ok",
                "sessions": store.list_sessions_and_results(self.server.db_path),
                "ranking": store.list_game_ranking(self.server.db_path),
            }
            return self.send(200, json.dumps(payload), "application/json")
        if path == "/sessions.json":
            payload = {
                "provenance": "simulated",
                "sessions": store.list_sessions_and_results(self.server.db_path, limit=100),
                "ranking": store.list_game_ranking(self.server.db_path, limit=100),
            }
            return self.send(
                200,
                json.dumps(payload, indent=2, ensure_ascii=False),
                "application/json; charset=utf-8",
                extra_headers={"Content-Disposition": 'attachment; filename="academy-sessoes-simuladas.json"'},
            )
        if path == "/health":
            fstate = store.get_flight_state(self.server.db_path)
            payload = {
                "status": "ok",
                "mode": "local-demo",
                "operation_mode": fstate["operation_mode"],
                "version": "GAME-EXP01-A",
                "contract_version": fstate["contract_version"],
                "world_id": fstate["world_id"],
                "experience_id": fstate["experience_id"],
                "command_id": fstate["command_id"],
                "session_id": fstate["session_id"],
                "flight_sync": True,
                "copilot": True,
                "flight_online": self.server.telemetry.is_online(),
                "active_scenario": fstate["scenario"],
                "command_seq": fstate["command_seq"],
                "identity": False,
            }
            return self.send(200, json.dumps(payload), "application/json")

        data = store.catalog(self.server.db_path)
        current_path = self.path if _STUDENT_NEXT_RE.match(self.path) else path
        layout_ctx = {
            "token": self.server.token,
            "operation_mode": data["mode"],
            "active_scenario": data["flight_state"]["scenario"],
            "active_world": data["flight_state"]["world_id"],
            "current_path": current_path,
        }

        if path == "/reports.csv":
            csv_body = views.render_reports_csv(data)
            return self.send(
                200,
                csv_body,
                "text/csv; charset=utf-8",
                extra_headers={"Content-Disposition": 'attachment; filename="academy-relatorio.csv"'},
            )

        if path == "/":
            body = views.render_dashboard(data, self.server.token, MONITOR)
            html_out = views.render_layout(
                "dashboard",
                "Ambiente de formação",
                "Painel administrativo e acompanhamento pedagógico local",
                body,
                MONITOR,
                top_actions='<a class="btn" href="/admin">Administração</a><a class="btn primary" href="/student">Área do aluno</a>',
                **layout_ctx,
            )
            return self.send(200, html_out)

        if path == "/admin":
            body = views.render_admin(data, self.server.token)
            html_out = views.render_layout(
                "admin",
                "Administração",
                "Gestão local de cursos, turmas, módulos, perfis fictícios e matrículas",
                body,
                MONITOR,
                top_actions='<a class="btn" href="/courses">Ver cursos</a><a class="btn" href="/cohorts">Ver turmas</a>',
                **layout_ctx,
            )
            return self.send(200, html_out)

        if path == "/courses":
            body = views.render_courses(data, self.server.token)
            html_out = views.render_layout(
                "courses",
                "Cursos e módulos",
                "Estrutura curricular local associada aos cenários do Flight Lab",
                body,
                MONITOR,
                top_actions='<a class="btn" href="/missions">Catálogo de missões</a>',
                **layout_ctx,
            )
            return self.send(200, html_out)

        if path == "/cohorts":
            body = views.render_cohorts(data, self.server.token)
            html_out = views.render_layout(
                "cohorts",
                "Turmas",
                "Agrupamento de matrículas fictícias e progresso agregado por turma",
                body,
                MONITOR,
                **layout_ctx,
            )
            return self.send(200, html_out)

        if path == "/student":
            try:
                selected = int(parse_qs(url.query).get("id", ["0"])[0])
            except ValueError:
                selected = 0
            body = views.render_student(data, self.server.token, selected, MONITOR)
            html_out = views.render_layout(
                "student",
                "Área do aluno",
                "Consulta de matrículas, cenários práticos e marcação manual de atividades",
                body,
                MONITOR,
                top_actions=f'<a class="btn" href="{MONITOR}" target="_blank" rel="noopener noreferrer">Monitor RC 2 ↗</a>',
                **layout_ctx,
            )
            return self.send(200, html_out)

        if path == "/missions":
            body = views.render_missions(data, self.server.token, MONITOR)
            html_out = views.render_layout(
                "missions",
                "Laboratório de missões",
                "Catálogo visual dos 6 cenários operacionais disponíveis no Flight Lab",
                body,
                MONITOR,
                top_actions=f'<a class="btn primary" href="{MONITOR}" target="_blank" rel="noopener noreferrer">Abrir Monitor RC 2 ↗</a>',
                **layout_ctx,
            )
            return self.send(200, html_out)

        if path == "/worlds":
            body = views.render_worlds(data, self.server.token, MONITOR)
            html_out = views.render_layout(
                "worlds",
                "Mundos e experiências",
                "Catálogo compartilhado de ambientes 3D e experiências parametrizadas",
                body,
                MONITOR,
                top_actions='<a class="btn" href="/copilot">Co-Pilot ao vivo</a><a class="btn" href="/missions">Missões</a>',
                **layout_ctx,
            )
            return self.send(200, html_out)

        if path == "/game":
            body = views.render_game(data, self.server.token, MONITOR)
            html_out = views.render_layout(
                "game",
                "Arena Game 3D",
                "Desafios cronometrados com checkpoints 3D, pontuação e medalhas no Flight Lab",
                body,
                MONITOR,
                top_actions='<a class="btn" href="/missions">Laboratório de missões</a>',
                **layout_ctx,
            )
            return self.send(200, html_out)

        if path == "/copilot":
            room_q = (parse_qs(url.query).get("room", [""])[0] or "").strip().upper()
            rooms_list = self.server.rooms.list_rooms()
            body = views.render_copilot(data, self.server.token, MONITOR, active_room=room_q, rooms_list=rooms_list)
            html_out = views.render_layout(
                "copilot",
                "Co-Pilot · Telemetria ao vivo",
                "Monitoramento de deslocamento, telemetria em tempo real e intervenção à distância",
                body,
                MONITOR,
                top_actions='<a class="btn" href="/game">Arena Game 3D</a><a class="btn" href="/missions">Missões</a>',
                **layout_ctx,
            )
            return self.send(200, html_out)

        if path == "/assessments":
            body = views.render_assessments(data, self.server.token)
            html_out = views.render_layout(
                "assessments",
                "Avaliações",
                "Observações manuais do instrutor separadas das autodeclarações",
                body,
                MONITOR,
                **layout_ctx,
            )
            return self.send(200, html_out)

        if path == "/reports":
            body = views.render_reports(data)
            html_out = views.render_layout(
                "reports",
                "Relatórios",
                "Indicadores consolidados do banco experimental local",
                body,
                MONITOR,
                top_actions='<a class="btn primary" href="/reports.csv">Exportar CSV</a>',
                **layout_ctx,
            )
            return self.send(200, html_out)

        not_found = views.render_layout(
            "dashboard",
            "Página não encontrada",
            "O endereço solicitado não existe no portal Academy",
            '<section class="card"><p class="muted">Rota não encontrada. <a href="/">Voltar para a visão geral</a>.</p></section>',
            MONITOR,
        )
        return self.send(404, not_found)

    def do_POST(self):
        if not self.allowed():
            return self.send(403, "Host inválido.", "text/plain; charset=utf-8")
        if not self._origin_ok():
            return self.send(403, "Origem inválida.", "text/plain; charset=utf-8")
        if self.path == "/api/telemetry":
            try:
                size = int(self.headers.get("Content-Length", "0"))
                if not 0 < size <= 16384 or self.headers.get_content_type() != "application/json":
                    raise ValueError("Telemetria inválida.")
                payload = json.loads(self.rfile.read(size).decode("utf-8"))
                room_code = str(payload.get("room_code") or "").strip().upper()
                if room_code:
                    res = self.server.rooms.ingest_telemetry(room_code, payload.get("player_id", ""), payload)
                    return self.send(200, json.dumps(res), "application/json")
                cp_cmd = self.server.telemetry.ingest(payload)
                return self.send(200, json.dumps({"status": "ok", "copilot": cp_cmd}), "application/json")
            except KeyError as exc:
                return self.send(404, json.dumps({"status": "error", "error": str(exc)}), "application/json")
            except (ValueError, UnicodeDecodeError, json.JSONDecodeError):
                return self.send(400, '{"status":"error"}', "application/json")
        if self.path in ("/api/rooms/create", "/api/rooms/join", "/api/rooms/leave", "/api/rooms/telemetry"):
            try:
                size = int(self.headers.get("Content-Length", "0"))
                if not 0 < size <= 16384 or self.headers.get_content_type() != "application/json":
                    raise ValueError("Requisição JSON inválida.")
                payload = json.loads(self.rfile.read(size).decode("utf-8"))
                if not isinstance(payload, dict):
                    raise ValueError("Payload JSON deve ser um objeto.")
                if self.path == "/api/rooms/create":
                    res = self.server.rooms.create_room(
                        host_name=payload.get("player_name", payload.get("host_name", "")),
                        avatar_id=payload.get("avatar_id", "falcon"),
                        world_id=payload.get("world_id", "LEGACY"),
                        room_name=payload.get("room_name", ""),
                        player_id=payload.get("player_id", ""),
                    )
                elif self.path == "/api/rooms/join":
                    res = self.server.rooms.join_room(
                        room_code=payload.get("room_code", ""),
                        player_name=payload.get("player_name", "PILOTO"),
                        avatar_id=payload.get("avatar_id", "falcon"),
                        player_id=payload.get("player_id", ""),
                    )
                elif self.path == "/api/rooms/leave":
                    res = self.server.rooms.leave_room(
                        room_code=payload.get("room_code", ""),
                        player_id=payload.get("player_id", ""),
                    )
                else:
                    res = self.server.rooms.ingest_telemetry(
                        room_code=payload.get("room_code", ""),
                        player_id=payload.get("player_id", ""),
                        payload=payload,
                    )
                return self.send(200, json.dumps(res), "application/json")
            except KeyError as exc:
                return self.send(404, json.dumps({"status": "error", "error": str(exc)}), "application/json")
            except (ValueError, UnicodeDecodeError, json.JSONDecodeError) as exc:
                return self.send(400, json.dumps({"status": "error", "error": str(exc)}), "application/json")
        if self.path in ("/api/flight-ack", "/api/flight-result"):
            svc_hdr = self.headers.get("X-SIS-Service-Token") or ""
            if not secrets.compare_digest(svc_hdr, self.server.service_token):
                return self.send(403, '{"status":"error","error":"invalid service token"}', "application/json")
            max_bytes = 8192 if self.path == "/api/flight-ack" else 32768
            try:
                size = int(self.headers.get("Content-Length", "0"))
                if not 0 < size <= max_bytes or self.headers.get_content_type() != "application/json":
                    raise ValueError("Requisição JSON inválida.")
                payload = json.loads(self.rfile.read(size).decode("utf-8"))
                if self.path == "/api/flight-ack":
                    res = store.record_flight_ack(self.server.db_path, payload)
                else:
                    res = store.record_flight_result(self.server.db_path, payload)
            except (ValueError, UnicodeDecodeError, json.JSONDecodeError, sqlite3.IntegrityError) as exc:
                return self.send(400, json.dumps({"status": "error", "error": str(exc)}), "application/json")
            return self.send(200, json.dumps(res), "application/json")
        if self.path != "/action":
            return self.send(
                404,
                views.render_layout("dashboard", "Não encontrado", "", '<section class="card">Rota inválida.</section>', MONITOR),
            )
        try:
            size = int(self.headers.get("Content-Length", "0"))
            if not 0 < size <= 16384 or self.headers.get_content_type() != "application/x-www-form-urlencoded":
                raise ValueError("Requisição inválida.")
            parsed = parse_qs(self.rfile.read(size).decode("utf-8"), max_num_fields=24, strict_parsing=True)
            if any(len(v) != 1 for v in parsed.values()):
                raise ValueError("Campos repetidos.")
            fields = {k: v[0] for k, v in parsed.items()}
            if not secrets.compare_digest(fields.get("csrf", ""), self.server.token):
                return self.send(403, "Token inválido.", "text/plain; charset=utf-8")
            action = fields["action"]
            if action == "create_room":
                created = self.server.rooms.create_room(
                    host_name=fields.get("host_name", "Web Host"),
                    world_id=fields.get("world_id", "LEGACY"),
                    room_name=fields.get("room_name", ""),
                )
                fields["next"] = f'/copilot?room={created["room_code"]}'
            elif action == "copilot_cmd":
                r_code = fields.get("room_code", "").strip().upper()
                t_pid = fields.get("target_player_id", "").strip()
                if r_code:
                    self.server.rooms.issue_command(
                        r_code,
                        t_pid,
                        fields.get("kind", ""),
                        fields.get("value", ""),
                        fields.get("message", ""),
                    )
                else:
                    self.server.telemetry.issue_copilot(
                        fields.get("kind", ""),
                        fields.get("value", ""),
                        fields.get("message", ""),
                        target_player_id=t_pid,
                    )
            else:
                store.apply(self.server.db_path, action, fields)
        except (ValueError, KeyError, OverflowError, sqlite3.IntegrityError):
            err_html = views.render_layout(
                "admin",
                "Não foi possível gravar",
                "Verifique os dados informados",
                '<section class="card"><p>Não foi possível gravar: campos inválidos, registro repetido ou vínculo inexistente.</p><p><a class="btn" href="/admin">Voltar para Administração</a></p></section>',
                MONITOR,
            )
            return self.send(400, err_html)

        self.send_response(303)
        self.send_header("Location", _safe_redirect(action, fields))
        self.send_header("Content-Length", "0")
        self.end_headers()


def _load_or_create_service_token(db_path):
    env_tok = (os.environ.get("SIS_ACADEMY_SERVICE_TOKEN") or "").strip()
    if env_tok:
        return env_tok
    tok_path = Path(db_path).with_suffix(".service_token")
    tok_path.parent.mkdir(parents=True, exist_ok=True)
    tok = secrets.token_urlsafe(32)
    if tok_path.exists():
        existing = tok_path.read_text(encoding="utf-8").strip()
        if existing:
            tok = existing
    tok_path.write_text(tok + "\n", encoding="utf-8")
    try:
        os.chmod(tok_path, 0o600)
    except OSError:
        pass
    return tok


def make_server(db_path, port=8796, initial_mode=None, host="127.0.0.1"):
    store.initialize(db_path)
    if initial_mode is not None:
        store.apply(db_path, "set_mode", {"mode": initial_mode})
    httpd = ThreadingHTTPServer((host, port), Handler)
    httpd.bind_host = host
    httpd.db_path = db_path
    httpd.token = secrets.token_urlsafe(32)
    httpd.service_token = _load_or_create_service_token(db_path)
    httpd.telemetry = telemetry.TelemetryHub()
    httpd.rooms = rooms.RoomManager()
    return httpd


def main(argv=None):
    default = (
        Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
        / "sis-simulator/academy/academy.sqlite3"
    )
    parser = argparse.ArgumentParser(description="Academy experimental local (sem autenticação)")
    parser.add_argument("--db", type=Path, default=default)
    parser.add_argument("--port", type=int, default=8796)
    parser.add_argument(
        "--host",
        default="127.0.0.1",
        help="Endereço de escuta (use 0.0.0.0 para permitir Co-Pilot na rede local)",
    )
    parser.add_argument(
        "--mode",
        choices=store.OPERATION_MODES,
        default=None,
        help="Define o modo inicial de operação (demo carrega dados fictícios se o banco estiver vazio)",
    )
    args = parser.parse_args(argv)
    with make_server(args.db, args.port, initial_mode=args.mode, host=args.host) as httpd:
        active_mode = store.get_operation_mode(args.db)
        print(f"Academy WORLDS-EXP00-A [modo: {active_mode}]: http://{args.host}:{httpd.server_port}", flush=True)
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            pass
