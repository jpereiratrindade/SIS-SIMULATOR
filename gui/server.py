"""Local HTTP/SSE monitor server and CLI entrypoint for SIS-SIMULATOR."""
import argparse
import json
import os
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from gui import bridge, rc2_compat, rc2_features

WEB_DIR = Path(__file__).resolve().parent / "web"
STATIC_FILES = {
    "/": ("index.html", "text/html; charset=utf-8"),
    "/index.html": ("index.html", "text/html; charset=utf-8"),
    "/style.css": ("style.css", "text/css; charset=utf-8"),
    "/app.js": ("app.js", "application/javascript; charset=utf-8"),
}
MIN_SSE_INTERVAL = 1.0 / 60.0
MAX_POST_BYTES = 16384
DEFAULT_CONFIG = (
    Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    / "rc2-joystick"
    / "calibration.json"
)


class _MonitorHTTPServer(ThreadingHTTPServer):
    allow_reuse_address = True
    daemon_threads = True

    def __init__(self, server_address, RequestHandlerClass, state, stop_event):
        self.state = state
        self.stop_event = stop_event
        super().__init__(server_address, RequestHandlerClass)


class _MonitorHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, format, *args):
        return

    def do_GET(self):
        path = self.path.split("?", 1)[0]
        if path in STATIC_FILES:
            filename, content_type = STATIC_FILES[path]
            self._serve_file(WEB_DIR / filename, content_type)
        elif path == "/api/state":
            self._serve_state()
        elif path == "/events":
            self._serve_sse()
        else:
            self.send_error(404, "Not Found")

    def _read_json_body(self):
        raw_len = self.headers.get("Content-Length")
        if raw_len is None:
            return None, (400, "Missing Content-Length")
        try:
            length = int(raw_len)
        except ValueError:
            return None, (400, "Invalid Content-Length")
        if length < 0:
            return None, (400, "Invalid Content-Length")
        if length > MAX_POST_BYTES:
            return None, (413, "Payload Too Large")
        raw = self.rfile.read(length) if length > 0 else b"{}"
        try:
            return json.loads(raw.decode("utf-8")), None
        except (UnicodeDecodeError, ValueError) as exc:
            return None, (400, f"Invalid JSON: {exc}")

    def _send_json(self, status, payload):
        body = json.dumps(payload, separators=(",", ":")).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        path = self.path.split("?", 1)[0]
        if path not in ("/api/rc2/control", "/api/calibration"):
            self.send_error(404, "Not Found")
            return

        body, err = self._read_json_body()
        if err is not None:
            code, msg = err
            self._send_json(code, {"ok": False, "error": msg})
            return

        try:
            if path == "/api/rc2/control":
                snap = self.server.state.apply_control(body)
                self._send_json(200, {"ok": True, "rc2": snap["rc2"]})
            else:
                snap = self.server.state.update_calibration(body)
                self._send_json(
                    200,
                    {
                        "ok": True,
                        "calibration": snap["calibration"],
                        "has_calibration": snap["has_calibration"],
                    },
                )
        except ValueError as exc:
            self._send_json(400, {"ok": False, "error": str(exc)})

    def _serve_file(self, file_path, content_type):
        try:
            data = file_path.read_bytes()
        except FileNotFoundError:
            self.send_error(404, "Not Found")
            return
        self.send_response(200)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def _serve_state(self):
        _, snap = self.server.state.snapshot()
        body = json.dumps(snap, separators=(",", ":")).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def _send_sse_frame(self, snap):
        payload = f"data: {json.dumps(snap, separators=(',', ':'))}\n\n".encode("utf-8")
        self.wfile.write(payload)
        self.wfile.flush()

    def _serve_sse(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream; charset=utf-8")
        self.send_header("Cache-Control", "no-cache")
        self.send_header("Connection", "keep-alive")
        self.send_header("X-Accel-Buffering", "no")
        self.end_headers()

        state = self.server.state
        stop_event = self.server.stop_event
        try:
            last_seq, snap = state.snapshot()
            self._send_sse_frame(snap)
            last_sent = time.monotonic()
            while not stop_event.is_set():
                seq, snap = state.wait_update(last_seq, timeout=0.5)
                if stop_event.is_set():
                    break
                now = time.monotonic()
                if seq == last_seq:
                    self.wfile.write(b": keepalive\n\n")
                    self.wfile.flush()
                    last_sent = now
                    continue
                wait_more = MIN_SSE_INTERVAL - (now - last_sent)
                if wait_more > 0:
                    stop_event.wait(wait_more)
                    if stop_event.is_set():
                        break
                    seq, snap = state.snapshot()
                last_seq = seq
                self._send_sse_frame(snap)
                last_sent = time.monotonic()
        except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError, OSError):
            pass


class WebMonitorServer:
    """Wrapper managing the background HTTP/SSE monitor thread."""

    def __init__(self, httpd, stop_event, thread, host):
        self.httpd = httpd
        self.stop_event = stop_event
        self.thread = thread
        self.host = host
        self.port = httpd.server_address[1]
        self.url = f"http://{host}:{self.port}"

    def stop(self):
        self.stop_event.set()
        self.httpd.state.notify_all()
        self.httpd.shutdown()
        self.httpd.server_close()
        self.thread.join(timeout=2.0)


def start_web_server(state, host="127.0.0.1", port=8795):
    """Start the monitor HTTP/SSE server in a background daemon thread."""
    stop_event = threading.Event()
    httpd = _MonitorHTTPServer((host, port), _MonitorHandler, state, stop_event)
    thread = threading.Thread(target=httpd.serve_forever, name="sis-simulator-web", daemon=True)
    thread.start()
    return WebMonitorServer(httpd, stop_event, thread, host)


def build_parser():
    ap = argparse.ArgumentParser(
        prog="run.py",
        description="SIS-SIMULATOR: monitor web e adaptador para o DJI RC 2 (consome dji-rc2-linux-joystick).",
    )
    ap.add_argument(
        "--engine-root",
        type=Path,
        default=None,
        help=f"caminho do repositório dji-rc2-linux-joystick (ou RC2_ENGINE_ROOT; padrão {rc2_compat.DEFAULT_ENGINE_ROOT})",
    )
    ap.add_argument("--host", default="127.0.0.1", help="host HTTP do monitor web (padrão 127.0.0.1)")
    ap.add_argument("--port", type=int, default=8795, help="porta HTTP do monitor web (padrão 8795)")
    ap.add_argument("--no-web", action="store_true", help="desativa o servidor web e executa apenas a bridge")
    ap.add_argument("--debug", action="store_true", help="imprime os valores brutos e de saída no terminal")
    ap.add_argument("--rate", type=float, default=100, help="taxa de polling dos sticks em Hz (padrão 100)")
    ap.add_argument(
        "--throttle-half",
        action="store_true",
        help="mapeia apenas a metade superior do stick de throttle (repouso = zero)",
    )
    ap.add_argument(
        "--config",
        type=Path,
        default=None,
        help=f"arquivo de calibração (padrão {DEFAULT_CONFIG})",
    )
    ap.add_argument("--calibrate", action="store_true", help="mede centro/min/max e salva em --config")
    ap.add_argument(
        "--stick-mode",
        choices=rc2_features.STICK_MODES,
        default=None,
        help="mapeamento dos sticks (mode1, mode2 ou mode3; padrão: salvo ou mode2)",
    )
    return ap


def main(argv=None):
    args = build_parser().parse_args(argv)
    try:
        engine = rc2_compat.load_engine(args.engine_root)
    except FileNotFoundError as exc:
        sys.exit(str(exc))

    if args.config is None:
        args.config = engine.rc2_joystick.DEFAULT_CONFIG

    if args.calibrate:
        engine.rc2_joystick.run_calibration(args)
    else:
        bridge.run_bridge(engine, args, start_web_server=start_web_server)
