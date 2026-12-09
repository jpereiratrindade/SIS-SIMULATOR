"""In-memory live telemetry buffer and remote Co-Pilot command queue for SIS-SIMULATOR Academy."""
import math
import threading
import time
from collections import deque

WORLD_MAP = {
    "home_pad": [0.0, 0.0],
    "tower": [16.0, -28.0],
    "cables_x": 14.0,
    "cables_z": [-18.0, -66.0],
    "fence_x": -18.0,
    "fence_z": [-12.0, -88.0],
    "checkpoints": [
        [0.0, -12.0],
        [-7.0, -24.0],
        [9.5, -28.0],
        [0.0, -44.0],
        [-4.0, -18.0],
    ],
}

ALLOWED_COPILOT_KINDS = (
    "callout",
    "wind",
    "gnss",
    "signal_loss",
    "battery",
    "rth",
    "pause",
    "reset_drone",
    "clear_trail",
)


def _num(payload, key, default=0.0, lo=-10000.0, hi=10000.0):
    raw = payload.get(key, default)
    try:
        val = float(raw)
    except (TypeError, ValueError):
        return float(default)
    if not math.isfinite(val):
        return float(default)
    return max(lo, min(hi, val))


def _text(payload, key, default="", max_len=120):
    return str(payload.get(key, default) or default).strip()[:max_len]


class TelemetryHub:
    """Thread-safe circular buffer of live Flight Lab telemetry and Co-Pilot commands."""

    def __init__(self):
        self._lock = threading.Lock()
        self._last_rx = 0.0
        self._latest = {}
        self._trail = deque(maxlen=360)
        self._events = deque(maxlen=40)
        self._copilot_seq = 0
        self._copilot_cmd = {"seq": 0, "kind": "", "value": "", "message": ""}

    def _log(self, text):
        self._events.append(f'{time.strftime("%H:%M:%S")} · {text}')

    def ingest(self, payload):
        if not isinstance(payload, dict):
            raise ValueError("Telemetry payload must be a JSON object.")
        raw_game = payload.get("game")
        if not isinstance(raw_game, dict):
            raw_game = {}

        snap = {
            "pos_x": round(_num(payload, "pos_x", 0.0, -500.0, 500.0), 2),
            "pos_z": round(_num(payload, "pos_z", 0.0, -500.0, 500.0), 2),
            "alt_m": round(_num(payload, "alt_m", 0.0, 0.0, 250.0), 2),
            "home_x": round(_num(payload, "home_x", 0.0, -500.0, 500.0), 2),
            "home_z": round(_num(payload, "home_z", 0.0, -500.0, 500.0), 2),
            "speed_ms": round(_num(payload, "speed_ms", 0.0, 0.0, 80.0), 2),
            "dist_home_m": round(_num(payload, "dist_home_m", 0.0, 0.0, 1000.0), 2),
            "heading_deg": round(_num(payload, "heading_deg", 0.0, 0.0, 360.0), 1),
            "battery_pct": round(_num(payload, "battery_pct", 100.0, 0.0, 100.0), 1),
            "voltage": round(_num(payload, "voltage", 16.8, 0.0, 30.0), 2),
            "satellites": int(_num(payload, "satellites", 18, 0, 40)),
            "signal_pct": round(_num(payload, "signal_pct", 100.0, 0.0, 100.0), 1),
            "wind_level": int(_num(payload, "wind_level", 0, 0, 3)),
            "wind_speed_ms": round(_num(payload, "wind_speed_ms", 0.0, 0.0, 40.0), 1),
            "wind_dir_deg": round(_num(payload, "wind_dir_deg", 45.0, 0.0, 360.0), 1),
            "gimbal_deg": round(_num(payload, "gimbal_deg", -7.0, -90.0, 30.0), 1),
            "zoom_factor": round(_num(payload, "zoom_factor", 1.0, 1.0, 8.0), 1),
            "photo_count": int(_num(payload, "photo_count", 0, 0, 9999)),
            "clips_count": int(_num(payload, "clips_count", 0, 0, 9999)),
            "collisions": int(_num(payload, "collisions", 0, 0, 9999)),
            "armed": bool(payload.get("armed", False)),
            "airborne": bool(payload.get("airborne", False)),
            "gnss_enabled": bool(payload.get("gnss_enabled", True)),
            "apas_enabled": bool(payload.get("apas_enabled", True)),
            "apas_braking": bool(payload.get("apas_braking", False)),
            "recording": bool(payload.get("recording", False)),
            "rth_active": bool(payload.get("rth_active", False)),
            "flight_pause": bool(payload.get("flight_pause", False)),
            "critical_autoland": bool(payload.get("critical_autoland", False)),
            "high_wind_warning": bool(payload.get("high_wind_warning", False)),
            "mode": _text(payload, "mode", "NORMAL", 20),
            "camera": _text(payload, "camera", "EXTERNA", 24),
            "scenario": _text(payload, "scenario", "LIVRE", 40),
            "rth_phase": _text(payload, "rth_phase", "IDLE", 20),
            "debrief": _text(payload, "debrief", "", 160),
            "game": {
                "active": bool(raw_game.get("active", False)),
                "finished": bool(raw_game.get("finished", False)),
                "score": int(_num(raw_game, "score", 0, 0, 99999)),
                "next_cp": int(_num(raw_game, "next_cp", 0, 0, 20)),
                "total_cp": int(_num(raw_game, "total_cp", 5, 1, 20)),
                "time_left_s": round(_num(raw_game, "time_left_s", 120.0, 0.0, 3600.0), 1),
                "medal": _text(raw_game, "medal", "", 24),
            },
        }

        with self._lock:
            prev = self._latest
            self._last_rx = time.monotonic()

            if prev and prev.get("scenario") != snap["scenario"]:
                self._trail.clear()
                self._log(f'Cenário alterado para {snap["scenario"]}')

            if not prev:
                self._log(f'Telemetria conectada ({snap["scenario"]})')
            else:
                if prev.get("armed") != snap["armed"]:
                    self._log("Motores ARMADOS" if snap["armed"] else "Motores DESARMADOS")
                if snap["collisions"] > prev.get("collisions", 0):
                    self._log(f'Colisão detectada (#{snap["collisions"]})')
                if snap["photo_count"] > prev.get("photo_count", 0):
                    self._log(f'Foto aérea #{snap["photo_count"]} registrada')
                prev_game = prev.get("game", {})
                if snap["game"]["finished"] and not prev_game.get("finished", False):
                    self._log(
                        f'Game finalizado: {snap["game"]["medal"]} ({snap["game"]["score"]} pts)'
                    )

            pt = [snap["pos_x"], snap["pos_z"], snap["alt_m"]]
            if not self._trail or math.hypot(pt[0] - self._trail[-1][0], pt[1] - self._trail[-1][1]) >= 0.25:
                self._trail.append(pt)

            self._latest = snap

    def is_online(self):
        with self._lock:
            return self._last_rx > 0.0 and (time.monotonic() - self._last_rx) <= 2.5

    def clear_trail(self):
        with self._lock:
            self._trail.clear()
            self._log("Rastro tático limpo pelo Co-Pilot")

    def issue_copilot(self, kind, value="", message=""):
        clean_kind = str(kind or "").strip()
        if clean_kind not in ALLOWED_COPILOT_KINDS:
            raise ValueError("Comando Co-Pilot inválido.")

        if clean_kind == "clear_trail":
            self.clear_trail()
            return self.latest_copilot()

        clean_msg = str(message or "").strip()
        clean_val = str(value or "").strip()

        if clean_kind == "callout":
            if not 1 <= len(clean_msg) <= 120:
                raise ValueError("Informe uma mensagem de 1 a 120 caracteres.")
            parsed_val = ""
        elif clean_kind == "wind":
            w_lvl = int(clean_val)
            if not 0 <= w_lvl <= 3:
                raise ValueError("Nível de vento deve ser entre 0 e 3.")
            parsed_val = w_lvl
        elif clean_kind == "battery":
            b_pct = float(clean_val)
            if not 5.0 <= b_pct <= 100.0:
                raise ValueError("Bateria deve estar entre 5% e 100%.")
            parsed_val = round(b_pct, 1)
        else:
            parsed_val = clean_val[:40]

        with self._lock:
            self._copilot_seq += 1
            self._copilot_cmd = {
                "seq": self._copilot_seq,
                "kind": clean_kind,
                "value": parsed_val,
                "message": clean_msg[:120],
            }
            desc = clean_msg if clean_kind == "callout" else f"{clean_kind} ({parsed_val})" if parsed_val != "" else clean_kind
            self._log(f"Co-Pilot → {desc}")
            return dict(self._copilot_cmd)

    def latest_copilot(self):
        with self._lock:
            return dict(self._copilot_cmd)

    def snapshot(self, flight_state):
        with self._lock:
            now = time.monotonic()
            age_ms = round((now - self._last_rx) * 1000) if self._last_rx > 0.0 else None
            online = self._last_rx > 0.0 and (now - self._last_rx) <= 2.5
            return {
                "online": online,
                "age_ms": age_ms,
                "latest": dict(self._latest),
                "trail": list(self._trail),
                "events": list(self._events)[-15:][::-1],
                "copilot": dict(self._copilot_cmd),
                "flight_state": flight_state,
                "world": WORLD_MAP,
            }
