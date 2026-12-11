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
    "wind_speed",
    "gnss",
    "signal_loss",
    "battery",
    "rth",
    "pause",
    "reset_drone",
    "clear_trail",
)

PLAYER_COLORS = (
    "#38bdf8",
    "#22c55e",
    "#f59e0b",
    "#ec4899",
    "#a855f7",
    "#14b8a6",
    "#f97316",
    "#ef4444",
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


def sanitize_telemetry(payload):
    if not isinstance(payload, dict):
        raise ValueError("Telemetry payload must be a JSON object.")
    raw_game = payload.get("game")
    if not isinstance(raw_game, dict):
        raw_game = {}

    return {
        "player_id": _text(payload, "player_id", "", 40),
        "player_name": _text(payload, "player_name", "", 24),
        "avatar_id": _text(payload, "avatar_id", "falcon", 24) or "falcon",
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


def parse_copilot_command(kind, value="", message=""):
    clean_kind = str(kind or "").strip()
    if clean_kind not in ALLOWED_COPILOT_KINDS:
        raise ValueError("Comando Co-Pilot inválido.")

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
    elif clean_kind == "wind_speed":
        w_spd = float(clean_val)
        if not math.isfinite(w_spd) or not 0.0 <= w_spd <= 25.0:
            raise ValueError("Velocidade do vento deve estar entre 0 e 25 m/s.")
        parsed_val = round(w_spd, 1)
    elif clean_kind == "battery":
        b_pct = float(clean_val)
        if not math.isfinite(b_pct) or not 0.0 <= b_pct <= 100.0:
            raise ValueError("Bateria deve estar entre 0% e 100%.")
        parsed_val = round(b_pct, 1)
    else:
        parsed_val = clean_val[:40]

    desc = clean_msg if clean_kind == "callout" else f"{clean_kind} ({parsed_val})" if parsed_val != "" else clean_kind
    return {
        "kind": clean_kind,
        "value": parsed_val,
        "message": clean_msg[:120],
        "desc": desc,
    }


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
        self._players = {}
        self._next_color_idx = 0

    def _log(self, text):
        self._events.append(f'{time.strftime("%H:%M:%S")} · {text}')

    def ingest(self, payload):
        snap = sanitize_telemetry(payload)
        pid = snap.get("player_id") or "local"
        pname = snap.get("player_name") or ("LOCAL" if pid == "local" else pid)

        with self._lock:
            now = time.monotonic()
            prev = self._latest
            self._last_rx = now

            slot = self._players.get(pid)
            if slot is None:
                slot = {
                    "player_id": pid,
                    "player_name": pname,
                    "avatar_id": snap.get("avatar_id") or "falcon",
                    "color": PLAYER_COLORS[self._next_color_idx % len(PLAYER_COLORS)],
                    "last_rx": 0.0,
                    "latest": {},
                    "trail": deque(maxlen=360),
                    "copilot_seq": self._copilot_seq,
                    "copilot_cmd": dict(self._copilot_cmd),
                }
                self._next_color_idx += 1
                self._players[pid] = slot
            else:
                slot["player_name"] = pname
                slot["avatar_id"] = snap.get("avatar_id") or slot["avatar_id"]

            if prev and prev.get("scenario") != snap["scenario"]:
                self._trail.clear()
                slot["trail"].clear()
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
            p_trail = slot["trail"]
            if not p_trail or math.hypot(pt[0] - p_trail[-1][0], pt[1] - p_trail[-1][1]) >= 0.25:
                p_trail.append(pt)

            slot["last_rx"] = now
            slot["latest"] = snap
            self._latest = snap
            return dict(slot["copilot_cmd"])

    def is_online(self):
        with self._lock:
            return self._last_rx > 0.0 and (time.monotonic() - self._last_rx) <= 2.5

    def clear_trail(self, target_player_id=""):
        target = str(target_player_id or "").strip()
        with self._lock:
            if not target or target == "ALL":
                self._trail.clear()
                for slot in self._players.values():
                    slot["trail"].clear()
                self._log("Rastro tático limpo pelo Co-Pilot")
            else:
                slot = self._players.get(target)
                if slot is not None:
                    slot["trail"].clear()
                    self._log(f'Rastro limpo ({slot["player_name"]})')

    def issue_copilot(self, kind, value="", message="", target_player_id=""):
        cmd_spec = parse_copilot_command(kind, value, message)
        target = str(target_player_id or "").strip()

        if cmd_spec["kind"] == "clear_trail":
            self.clear_trail(target)
            return self.latest_copilot()

        with self._lock:
            if not target or target == "ALL":
                self._copilot_seq += 1
                self._copilot_cmd = {
                    "seq": self._copilot_seq,
                    "kind": cmd_spec["kind"],
                    "value": cmd_spec["value"],
                    "message": cmd_spec["message"],
                }
                for slot in self._players.values():
                    slot["copilot_seq"] += 1
                    slot["copilot_cmd"] = {
                        "seq": slot["copilot_seq"],
                        "kind": cmd_spec["kind"],
                        "value": cmd_spec["value"],
                        "message": cmd_spec["message"],
                    }
                self._log(f'Co-Pilot → {cmd_spec["desc"]}')
                return dict(self._copilot_cmd)

            slot = self._players.get(target)
            if slot is None:
                raise ValueError(f"Jogador '{target}' não encontrado.")
            slot["copilot_seq"] += 1
            slot["copilot_cmd"] = {
                "seq": slot["copilot_seq"],
                "kind": cmd_spec["kind"],
                "value": cmd_spec["value"],
                "message": cmd_spec["message"],
            }
            self._log(f'Co-Pilot [{slot["player_name"]}] → {cmd_spec["desc"]}')
            return dict(slot["copilot_cmd"])

    def latest_copilot(self, player_id=""):
        pid = str(player_id or "").strip()
        with self._lock:
            if pid and pid in self._players:
                return dict(self._players[pid]["copilot_cmd"])
            return dict(self._copilot_cmd)

    def snapshot(self, flight_state):
        with self._lock:
            now = time.monotonic()
            age_ms = round((now - self._last_rx) * 1000) if self._last_rx > 0.0 else None
            online = self._last_rx > 0.0 and (now - self._last_rx) <= 2.5
            players_out = []
            for pid, slot in self._players.items():
                rx = slot["last_rx"]
                p_online = rx > 0.0 and (now - rx) <= 2.5
                p_age = round((now - rx) * 1000) if rx > 0.0 else None
                players_out.append({
                    "player_id": pid,
                    "player_name": slot["player_name"],
                    "avatar_id": slot["avatar_id"],
                    "color": slot["color"],
                    "online": p_online,
                    "age_ms": p_age,
                    "latest": dict(slot["latest"]),
                    "trail": list(slot["trail"]),
                    "copilot": dict(slot["copilot_cmd"]),
                })
            return {
                "online": online,
                "age_ms": age_ms,
                "players": players_out,
                "latest": dict(self._latest),
                "trail": list(self._trail),
                "events": list(self._events)[-15:][::-1],
                "copilot": dict(self._copilot_cmd),
                "flight_state": flight_state,
                "world": WORLD_MAP,
            }
