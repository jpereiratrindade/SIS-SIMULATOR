"""Unit and integration tests for the single-command sis-simulator launcher."""
import json
import os
import socket
import stat
import subprocess
import tempfile
import unittest
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import threading

from gui import bridge, rc2_compat, server

REPO_ROOT = Path(__file__).resolve().parents[1]
LAUNCHER = REPO_ROOT / "tools" / "sis-simulator"


class _ConflictHandler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        return

    def do_GET(self):
        self.send_response(404)
        self.end_headers()


class LauncherTests(unittest.TestCase):
    def _make_fake_godot(self, tmp_dir: Path, args_out: Path) -> Path:
        fake_godot = tmp_dir / "fake-godot"
        fake_godot.write_text(
            f"""#!/usr/bin/env bash
set -euo pipefail
if [[ "${{1:-}}" == "--version" ]]; then
  echo "4.7.2.stable.official.ed1daf0bf"
  exit 0
fi
printf '%s\\n' "$@" > "{args_out}"
exit 0
""",
            encoding="utf-8",
        )
        fake_godot.chmod(fake_godot.stat().st_mode | stat.S_IXUSR)
        return fake_godot

    def test_help_documents_key_options(self):
        proc = subprocess.run(
            [str(LAUNCHER), "--help"],
            cwd=str(REPO_ROOT),
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        for flag in (
            "--web",
            "--no-web",
            "--game",
            "--free",
            "--academy",
            "--no-academy",
            "--academy-port",
            "--academy-root",
            "--audio-out",
            "--no-flight",
            "--no-bridge",
            "--world",
            "--parallel",
            "--station",
            "--screen",
            "--fullscreen",
            "--windowed",
            "--maximized",
            "--max-fps",
            "--quality",
            "--scene",
            "--install",
            "--probe",
            "--stick-mode",
        ):
            self.assertIn(flag, proc.stdout)

    def test_install_and_uninstall_in_temp_home(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            home_dir = tmp_path / "home"
            xdg_data = tmp_path / "xdg_data"
            home_dir.mkdir()
            env = os.environ.copy()
            env["HOME"] = str(home_dir)
            env["XDG_DATA_HOME"] = str(xdg_data)

            install_proc = subprocess.run(
                [str(LAUNCHER), "--install"],
                cwd=str(REPO_ROOT),
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(install_proc.returncode, 0, install_proc.stderr)

            bin_link = home_dir / ".local" / "bin" / "sis-simulator"
            desktop_file = xdg_data / "applications" / "sis-simulator.desktop"
            self.assertTrue(bin_link.is_symlink())
            self.assertEqual(bin_link.resolve(), LAUNCHER.resolve())
            self.assertTrue(desktop_file.is_file())
            desktop_text = desktop_file.read_text(encoding="utf-8")
            self.assertIn(f"Exec={bin_link}", desktop_text)
            self.assertIn("Name=SIS-SIMULATOR", desktop_text)

            uninstall_proc = subprocess.run(
                [str(LAUNCHER), "--uninstall"],
                cwd=str(REPO_ROOT),
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(uninstall_proc.returncode, 0, uninstall_proc.stderr)
            self.assertFalse(bin_link.exists() or bin_link.is_symlink())
            self.assertFalse(desktop_file.exists())

    def test_no_bridge_resolves_relative_scene_and_forwards_args(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            args_out = tmp_path / "godot_args.txt"
            fake_godot = self._make_fake_godot(tmp_path, args_out)
            scene_file = tmp_path / "foo.glb"
            scene_file.write_bytes(b"glb")

            env = os.environ.copy()
            env["GODOT_BIN"] = str(fake_godot)

            proc = subprocess.run(
                [
                    str(LAUNCHER),
                    "--no-bridge",
                    "--scene",
                    "foo.glb",
                    "--",
                    "--smoke-test",
                ],
                cwd=str(tmp_path),
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            recorded = args_out.read_text(encoding="utf-8").splitlines()
            self.assertIn(f"--scene={scene_file.resolve()}", recorded)
            self.assertIn("--smoke-test", recorded)

    def test_reuses_existing_bridge_without_stopping_it(self):
        engine = rc2_compat.load_engine()
        cal = engine.rc2_joystick.load_calibration(Path("/nonexistent"))
        state = bridge.BridgeState(
            engine=engine,
            cal=cal,
            nodes=["/dev/input/event99"],
            target_rate=100,
            throttle_half=False,
            config_path="/nonexistent",
        )
        srv = server.start_web_server(state, "127.0.0.1", 0)
        try:
            with tempfile.TemporaryDirectory() as tmp:
                tmp_path = Path(tmp)
                args_out = tmp_path / "godot_args.txt"
                fake_godot = self._make_fake_godot(tmp_path, args_out)
                env = os.environ.copy()
                env["GODOT_BIN"] = str(fake_godot)

                proc = subprocess.run(
                    [str(LAUNCHER), "--no-web", "--no-academy", "--port", str(srv.port)],
                    cwd=str(REPO_ROOT),
                    env=env,
                    capture_output=True,
                    text=True,
                    check=False,
                )
                self.assertEqual(proc.returncode, 0, proc.stderr)
                self.assertIn("Reutilizando bridge ativa", proc.stdout)
                self.assertIn("--game", args_out.read_text(encoding="utf-8").splitlines())

                opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
                with opener.open(srv.url + "/api/state", timeout=2) as resp:
                    self.assertEqual(resp.status, 200)
                    payload = json.loads(resp.read().decode("utf-8"))
                    self.assertIn("channels", payload)
        finally:
            srv.stop()

    def test_probe_ignores_http_proxy_with_cidr_no_proxy(self):
        engine = rc2_compat.load_engine()
        cal = engine.rc2_joystick.load_calibration(Path("/nonexistent"))
        state = bridge.BridgeState(
            engine=engine,
            cal=cal,
            nodes=["/dev/input/event99"],
            target_rate=100,
            throttle_half=False,
            config_path="/nonexistent",
        )
        srv = server.start_web_server(state, "127.0.0.1", 0)
        proxy = ThreadingHTTPServer(("127.0.0.1", 0), _ConflictHandler)
        proxy_thread = threading.Thread(target=proxy.serve_forever, daemon=True)
        proxy_thread.start()
        try:
            proxy_port = proxy.server_address[1]
            with tempfile.TemporaryDirectory() as tmp:
                tmp_path = Path(tmp)
                args_out = tmp_path / "godot_args.txt"
                fake_godot = self._make_fake_godot(tmp_path, args_out)
                env = os.environ.copy()
                env["GODOT_BIN"] = str(fake_godot)
                env["http_proxy"] = f"http://127.0.0.1:{proxy_port}/"
                env["HTTP_PROXY"] = f"http://127.0.0.1:{proxy_port}/"
                env["no_proxy"] = "localhost,127.0.0.0/8,::1"

                proc = subprocess.run(
                    [str(LAUNCHER), "--no-web", "--no-academy", "--port", str(srv.port)],
                    cwd=str(REPO_ROOT),
                    env=env,
                    capture_output=True,
                    text=True,
                    check=False,
                )
                self.assertEqual(proc.returncode, 0, proc.stderr)
                self.assertIn("Reutilizando bridge ativa", proc.stdout)
                self.assertIn("--game", args_out.read_text(encoding="utf-8").splitlines())
        finally:
            proxy.shutdown()
            proxy.server_close()
            proxy_thread.join(timeout=2.0)
            srv.stop()

    def test_port_conflict_returns_nonzero(self):
        httpd = ThreadingHTTPServer(("127.0.0.1", 0), _ConflictHandler)
        thread = threading.Thread(target=httpd.serve_forever, daemon=True)
        thread.start()
        try:
            port = httpd.server_address[1]
            proc = subprocess.run(
                [str(LAUNCHER), "--no-web", "--no-academy", "--port", str(port), "--no-flight"],
                cwd=str(REPO_ROOT),
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertNotEqual(proc.returncode, 0)
            self.assertIn("ocupada", proc.stderr)
        finally:
            httpd.shutdown()
            httpd.server_close()
            thread.join(timeout=2.0)

    def test_default_launches_game_mode_and_free_disables_it(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            args_out = tmp_path / "godot_args.txt"
            fake_godot = self._make_fake_godot(tmp_path, args_out)
            env = os.environ.copy()
            env["GODOT_BIN"] = str(fake_godot)

            proc_game = subprocess.run(
                [str(LAUNCHER), "--no-bridge", "--no-academy", "--no-web"],
                cwd=str(tmp_path),
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc_game.returncode, 0, proc_game.stderr)
            recorded_game = args_out.read_text(encoding="utf-8").splitlines()
            self.assertIn("--game", recorded_game)
            self.assertIn("--audio-out=hdmi", recorded_game)

            args_out.unlink()
            proc_free = subprocess.run(
                [
                    str(LAUNCHER),
                    "--no-bridge",
                    "--no-academy",
                    "--no-web",
                    "--free",
                    "--world",
                    "pampa",
                    "--audio-out",
                    "default",
                ],
                cwd=str(tmp_path),
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc_free.returncode, 0, proc_free.stderr)
            recorded_free = args_out.read_text(encoding="utf-8").splitlines()
            self.assertNotIn("--game", recorded_free)
            self.assertIn("--world=PAMPA", recorded_free)
            self.assertIn("--audio-out=default", recorded_free)

    def test_starts_and_stops_owned_academy_and_reuses_external(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            args_out = tmp_path / "godot_args.txt"
            mode_out = tmp_path / "academy_mode.txt"
            fake_godot = self._make_fake_godot(tmp_path, args_out)

            pkg = tmp_path / "academy"
            pkg.mkdir()
            (pkg / "__init__.py").write_text("", encoding="utf-8")
            (pkg / "__main__.py").write_text(
                f"""import argparse, json, signal
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ap = argparse.ArgumentParser()
ap.add_argument("--host", default="127.0.0.1")
ap.add_argument("--port", type=int, default=8796)
ap.add_argument("--mode", default="local")
args = ap.parse_args()
with open({str(mode_out)!r}, "w", encoding="utf-8") as fh:
    fh.write(args.mode)

class H(BaseHTTPRequestHandler):
    def log_message(self, fmt, *a):
        return
    def do_GET(self):
        if self.path == "/api/flight-state":
            body = json.dumps({{"status": "ok", "operation_mode": args.mode}}).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        else:
            self.send_response(404)
            self.end_headers()

srv = ThreadingHTTPServer((args.host, args.port), H)
def _stop(_sig, _frm):
    raise KeyboardInterrupt()
signal.signal(signal.SIGINT, _stop)
signal.signal(signal.SIGTERM, _stop)
try:
    srv.serve_forever()
except KeyboardInterrupt:
    pass
finally:
    srv.server_close()
""",
                encoding="utf-8",
            )

            with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
                s.bind(("127.0.0.1", 0))
                free_port = s.getsockname()[1]

            env = os.environ.copy()
            env["GODOT_BIN"] = str(fake_godot)

            proc = subprocess.run(
                [
                    str(LAUNCHER),
                    "--no-bridge",
                    "--no-web",
                    "--academy-root",
                    str(tmp_path),
                    "--academy-port",
                    str(free_port),
                ],
                cwd=str(REPO_ROOT),
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertIn("Academy iniciado", proc.stdout)
            self.assertEqual(mode_out.read_text(encoding="utf-8"), "game")
            self.assertIn("--game", args_out.read_text(encoding="utf-8").splitlines())

            opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
            with self.assertRaises(Exception):
                opener.open(f"http://127.0.0.1:{free_port}/api/flight-state", timeout=0.5)

            class _ExtHandler(BaseHTTPRequestHandler):
                def log_message(self, fmt, *a):
                    return

                def do_GET(self):
                    if self.path == "/api/flight-state":
                        body = b'{"status":"ok","operation_mode":"game"}'
                        self.send_response(200)
                        self.send_header("Content-Type", "application/json")
                        self.send_header("Content-Length", str(len(body)))
                        self.end_headers()
                        self.wfile.write(body)
                    else:
                        self.send_response(404)
                        self.end_headers()

            ext_srv = ThreadingHTTPServer(("127.0.0.1", 0), _ExtHandler)
            ext_thread = threading.Thread(target=ext_srv.serve_forever, daemon=True)
            ext_thread.start()
            try:
                ext_port = ext_srv.server_address[1]
                proc_reuse = subprocess.run(
                    [str(LAUNCHER), "--no-bridge", "--no-web", "--academy-port", str(ext_port)],
                    cwd=str(REPO_ROOT),
                    env=env,
                    capture_output=True,
                    text=True,
                    check=False,
                )
                self.assertEqual(proc_reuse.returncode, 0, proc_reuse.stderr)
                self.assertIn("Reutilizando Academy ativo", proc_reuse.stdout)
                with opener.open(f"http://127.0.0.1:{ext_port}/api/flight-state", timeout=2) as resp:
                    self.assertEqual(resp.status, 200)
            finally:
                ext_srv.shutdown()
                ext_srv.server_close()
                ext_thread.join(timeout=2.0)

    def test_parallel_presentation_flags_and_monitor_compat(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            args_out = tmp_path / "godot_args.txt"
            fake_godot = self._make_fake_godot(tmp_path, args_out)
            env = os.environ.copy()
            env["GODOT_BIN"] = str(fake_godot)

            proc_par = subprocess.run(
                [
                    str(LAUNCHER),
                    "--no-bridge",
                    "--no-academy",
                    "--no-web",
                    "--parallel",
                    "--screen",
                    "2",
                    "--fullscreen",
                    "--max-fps",
                    "60",
                    "--quality",
                    "alta",
                ],
                cwd=str(tmp_path),
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc_par.returncode, 0, proc_par.stderr)
            recorded_par = args_out.read_text(encoding="utf-8").splitlines()
            for expected in ("--parallel", "--screen=2", "--fullscreen", "--max-fps=60", "--quality=alta"):
                self.assertIn(expected, recorded_par)

            args_out.unlink()
            proc_sta = subprocess.run(
                [
                    str(LAUNCHER),
                    "--no-bridge",
                    "--no-academy",
                    "--no-web",
                    "--station",
                    "--windowed",
                    "--max-fps=30",
                ],
                cwd=str(tmp_path),
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc_sta.returncode, 0, proc_sta.stderr)
            recorded_sta = args_out.read_text(encoding="utf-8").splitlines()
            for expected in ("--station", "--windowed", "--max-fps=30"):
                self.assertIn(expected, recorded_sta)

            args_out.unlink()
            proc_bad_screen = subprocess.run(
                [str(LAUNCHER), "--no-bridge", "--no-academy", "--no-web", "--screen", "0"],
                cwd=str(tmp_path),
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertNotEqual(proc_bad_screen.returncode, 0)
            self.assertIn("--screen", proc_bad_screen.stderr)

            proc_bad_fps = subprocess.run(
                [str(LAUNCHER), "--no-bridge", "--no-academy", "--no-web", "--max-fps", "abc"],
                cwd=str(tmp_path),
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertNotEqual(proc_bad_fps.returncode, 0)
            self.assertIn("--max-fps", proc_bad_fps.stderr)

            # Existing --monitor flag remains a synonym for --no-flight (does not start Godot)
            proc_monitor = subprocess.run(
                [str(LAUNCHER), "--monitor", "--no-bridge", "--no-academy", "--no-web"],
                cwd=str(tmp_path),
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc_monitor.returncode, 2)
            self.assertIn("--no-flight", proc_monitor.stderr)
            self.assertFalse(args_out.exists())


if __name__ == "__main__":
    unittest.main()
