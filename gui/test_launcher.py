"""Unit and integration tests for the single-command sis-simulator launcher."""
import json
import os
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
        for flag in ("--web", "--no-flight", "--no-bridge", "--scene", "--install", "--probe", "--stick-mode"):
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
                    [str(LAUNCHER), "--port", str(srv.port)],
                    cwd=str(REPO_ROOT),
                    env=env,
                    capture_output=True,
                    text=True,
                    check=False,
                )
                self.assertEqual(proc.returncode, 0, proc.stderr)
                self.assertIn("Reutilizando bridge ativa", proc.stdout)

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
                    [str(LAUNCHER), "--port", str(srv.port)],
                    cwd=str(REPO_ROOT),
                    env=env,
                    capture_output=True,
                    text=True,
                    check=False,
                )
                self.assertEqual(proc.returncode, 0, proc.stderr)
                self.assertIn("Reutilizando bridge ativa", proc.stdout)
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
                [str(LAUNCHER), "--port", str(port), "--no-flight"],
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


if __name__ == "__main__":
    unittest.main()
