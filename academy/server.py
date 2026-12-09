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

from . import assets, store, views

MONITOR = "http://127.0.0.1:8795/"
_ALLOWED_NEXT = {"/", "/admin", "/courses", "/cohorts", "/student", "/missions", "/game", "/assessments", "/reports"}
_STUDENT_NEXT_RE = re.compile(r"^/student\?id=[1-9][0-9]*$")


def _safe_redirect(action, fields):
    raw_next = str(fields.get("next") or "").strip()
    if raw_next in _ALLOWED_NEXT or _STUDENT_NEXT_RE.match(raw_next):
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
            "default-src 'none'; style-src 'self'; img-src 'self' data:; form-action 'self'; frame-ancestors 'none'; base-uri 'none'",
        )
        if extra_headers:
            for k, v in extra_headers.items():
                self.send_header(k, v)
        self.end_headers()
        self.wfile.write(data)

    def allowed(self):
        return self.headers.get("Host") in {
            f"127.0.0.1:{self.server.server_port}",
            f"localhost:{self.server.server_port}",
        }

    def do_GET(self):
        if not self.allowed():
            return self.send(403, "Host inválido.", "text/plain; charset=utf-8")
        url = urlsplit(self.path)
        path = url.path

        if path == "/academy.css":
            return self.send(200, assets.CSS, "text/css; charset=utf-8")
        if path == "/api/flight-state":
            return self.send(200, json.dumps(store.get_flight_state(self.server.db_path)), "application/json")
        if path == "/health":
            fstate = store.get_flight_state(self.server.db_path)
            payload = {
                "status": "ok",
                "mode": "local-demo",
                "operation_mode": fstate["operation_mode"],
                "version": "ACADEMY-EXP00-D",
                "flight_sync": True,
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
        if self.path != "/action":
            return self.send(
                404,
                views.render_layout("dashboard", "Não encontrado", "", '<section class="card">Rota inválida.</section>', MONITOR),
            )
        origin = self.headers.get("Origin")
        expected_origin = f'http://{self.headers.get("Host")}'
        if origin and origin != expected_origin:
            fetch_site = (self.headers.get("Sec-Fetch-Site") or "").lower()
            if not (origin == "null" and fetch_site == "same-origin"):
                return self.send(403, "Origem inválida.", "text/plain; charset=utf-8")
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


def make_server(db_path, port=8796, initial_mode=None):
    store.initialize(db_path)
    if initial_mode is not None:
        store.apply(db_path, "set_mode", {"mode": initial_mode})
    httpd = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    httpd.db_path = db_path
    httpd.token = secrets.token_urlsafe(32)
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
        "--mode",
        choices=store.OPERATION_MODES,
        default=None,
        help="Define o modo inicial de operação (demo carrega dados fictícios se o banco estiver vazio)",
    )
    args = parser.parse_args(argv)
    with make_server(args.db, args.port, initial_mode=args.mode) as httpd:
        active_mode = store.get_operation_mode(args.db)
        print(f"Academy EXP00-D [modo: {active_mode}]: http://127.0.0.1:{httpd.server_port}", flush=True)
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            pass
