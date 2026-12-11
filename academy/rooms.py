"""In-memory multiplayer room manager (N players, join codes, separate trails, per-player controls)."""
import math
import secrets
import threading
import time
from collections import deque

from . import telemetry

_CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
_VALID_WORLDS = {"LEGACY", "ARENA", "PAMPA", "FARM"}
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


class RoomManager:
    """Thread-safe multiplayer rooms for N simultaneous Flight Lab pilots and Co-Pilot observers."""

    def __init__(self, online_ttl_s=3.0):
        self._lock = threading.Lock()
        self._online_ttl_s = float(online_ttl_s)
        self._rooms = {}

    def _new_code_locked(self):
        for _ in range(32):
            code = "".join(secrets.choice(_CODE_ALPHABET) for _ in range(6))
            if code not in self._rooms:
                return code
        return secrets.token_hex(3).upper()

    def _new_player_slot(self, player_id, player_name, avatar_id, color_idx):
        return {
            "player_id": player_id,
            "player_name": player_name,
            "avatar_id": avatar_id,
            "color": PLAYER_COLORS[color_idx % len(PLAYER_COLORS)],
            "last_rx": 0.0,
            "latest": {},
            "trail": deque(maxlen=360),
            "copilot_seq": 0,
            "copilot_cmd": {"seq": 0, "kind": "", "value": "", "message": ""},
        }

    def _room_summary_locked(self, room):
        now = time.monotonic()
        online_count = sum(
            1
            for p in room["players"].values()
            if p["last_rx"] > 0.0 and (now - p["last_rx"]) <= self._online_ttl_s
        )
        return {
            "room_code": room["code"],
            "room_name": room["name"],
            "world_id": room["world_id"],
            "host_name": room["host_name"],
            "player_count": len(room["players"]),
            "online_count": online_count,
            "created_at": room["created_at"],
        }

    def _log_locked(self, room, text):
        room["events"].append(f'{time.strftime("%H:%M:%S")} · {text}')

    def create_room(self, host_name="", avatar_id="falcon", world_id="LEGACY", room_name="", player_id=""):
        clean_world = str(world_id or "LEGACY").strip().upper()
        if clean_world not in _VALID_WORLDS:
            clean_world = "LEGACY"
        clean_host = str(host_name or "").strip()[:24]
        clean_avatar = str(avatar_id or "falcon").strip()[:24] or "falcon"
        clean_room_name = str(room_name or "").strip()[:48]
        clean_pid = str(player_id or "").strip()[:40]

        with self._lock:
            code = self._new_code_locked()
            room = {
                "code": code,
                "name": clean_room_name or f"Sala {code}",
                "world_id": clean_world,
                "host_name": clean_host or "Web Host",
                "created_at": time.strftime("%H:%M"),
                "players": {},
                "next_color_idx": 0,
                "events": deque(maxlen=60),
            }
            assigned_pid = ""
            assigned_color = PLAYER_COLORS[0]
            if clean_host or clean_pid:
                assigned_pid = clean_pid or f"p_{secrets.token_hex(4)}"
                slot = self._new_player_slot(
                    assigned_pid,
                    clean_host or "PILOTO-1",
                    clean_avatar,
                    room["next_color_idx"],
                )
                room["next_color_idx"] += 1
                room["players"][assigned_pid] = slot
                assigned_color = slot["color"]
                self._log_locked(room, f'Sala {code} criada por {slot["player_name"]} ({clean_world})')
            else:
                self._log_locked(room, f"Sala {code} criada ({clean_world})")
            self._rooms[code] = room
            return {
                "status": "ok",
                "room_code": code,
                "player_id": assigned_pid,
                "color": assigned_color,
                "world_id": clean_world,
                "room": self._room_summary_locked(room),
            }

    def join_room(self, room_code, player_name="PILOTO", avatar_id="falcon", player_id=""):
        code = str(room_code or "").strip().upper()
        clean_name = str(player_name or "PILOTO").strip()[:24] or "PILOTO"
        clean_avatar = str(avatar_id or "falcon").strip()[:24] or "falcon"
        clean_pid = str(player_id or "").strip()[:40]

        with self._lock:
            room = self._rooms.get(code)
            if room is None:
                raise KeyError(f"Sala '{code}' não encontrada.")
            pid = clean_pid or f"p_{secrets.token_hex(4)}"
            slot = room["players"].get(pid)
            if slot is None:
                slot = self._new_player_slot(pid, clean_name, clean_avatar, room["next_color_idx"])
                room["next_color_idx"] += 1
                room["players"][pid] = slot
                self._log_locked(room, f"{clean_name} entrou na sala")
            else:
                slot["player_name"] = clean_name
                slot["avatar_id"] = clean_avatar
            return {
                "status": "ok",
                "room_code": code,
                "player_id": pid,
                "color": slot["color"],
                "world_id": room["world_id"],
                "room": self._room_summary_locked(room),
            }

    def leave_room(self, room_code, player_id):
        code = str(room_code or "").strip().upper()
        pid = str(player_id or "").strip()[:40]
        with self._lock:
            room = self._rooms.get(code)
            if room is None:
                return {"status": "ok", "removed": False}
            slot = room["players"].pop(pid, None)
            if slot is not None:
                self._log_locked(room, f'{slot["player_name"]} saiu da sala')
            return {"status": "ok", "removed": slot is not None}

    def ingest_telemetry(self, room_code, player_id, payload):
        code = str(room_code or "").strip().upper()
        if not isinstance(payload, dict):
            raise ValueError("Telemetry payload must be a JSON object.")
        snap = telemetry.sanitize_telemetry(payload)
        clean_pid = str(player_id or payload.get("player_id") or "").strip()[:40] or "local"
        clean_name = str(payload.get("player_name") or snap.get("player_name") or clean_pid).strip()[:24] or "PILOTO"
        clean_avatar = str(payload.get("avatar_id") or snap.get("avatar_id") or "falcon").strip()[:24] or "falcon"

        with self._lock:
            room = self._rooms.get(code)
            if room is None:
                raise KeyError(f"Sala '{code}' não encontrada.")
            now = time.monotonic()
            slot = room["players"].get(clean_pid)
            if slot is None:
                slot = self._new_player_slot(clean_pid, clean_name, clean_avatar, room["next_color_idx"])
                room["next_color_idx"] += 1
                room["players"][clean_pid] = slot
                self._log_locked(room, f"{clean_name} conectou na sala")
            else:
                slot["player_name"] = clean_name
                slot["avatar_id"] = clean_avatar

            prev = slot["latest"]
            slot["last_rx"] = now
            if prev:
                if prev.get("armed") != snap["armed"]:
                    self._log_locked(room, f'[{clean_name}] ' + ("ARMADO" if snap["armed"] else "DESARMADO"))
                if snap["collisions"] > prev.get("collisions", 0):
                    self._log_locked(room, f'[{clean_name}] Colisão #{snap["collisions"]}')
                if snap["photo_count"] > prev.get("photo_count", 0):
                    self._log_locked(room, f'[{clean_name}] Foto #{snap["photo_count"]}')
            slot["latest"] = snap

            pt = [snap["pos_x"], snap["pos_z"], snap["alt_m"]]
            trail = slot["trail"]
            if not trail or math.hypot(pt[0] - trail[-1][0], pt[1] - trail[-1][1]) >= 0.25:
                trail.append(pt)

            peers = []
            for other_pid, other in room["players"].items():
                if other_pid == clean_pid:
                    continue
                if other["last_rx"] <= 0.0 or (now - other["last_rx"]) > self._online_ttl_s:
                    continue
                olat = other["latest"]
                peers.append({
                    "player_id": other_pid,
                    "player_name": other["player_name"],
                    "avatar_id": other["avatar_id"],
                    "color": other["color"],
                    "pos_x": olat.get("pos_x", 0.0),
                    "pos_z": olat.get("pos_z", 0.0),
                    "alt_m": olat.get("alt_m", 0.0),
                    "heading_deg": olat.get("heading_deg", 0.0),
                    "armed": bool(olat.get("armed", False)),
                    "airborne": bool(olat.get("airborne", False)),
                    "trail": list(other["trail"])[-60:],
                })

            return {
                "status": "ok",
                "room_code": code,
                "player_id": clean_pid,
                "world_id": room["world_id"],
                "peers": peers,
                "copilot": dict(slot["copilot_cmd"]),
            }

    def issue_command(self, room_code, target_player_id, kind, value="", message=""):
        code = str(room_code or "").strip().upper()
        cmd_spec = telemetry.parse_copilot_command(kind, value, message)
        target = str(target_player_id or "").strip()

        with self._lock:
            room = self._rooms.get(code)
            if room is None:
                raise KeyError(f"Sala '{code}' não encontrada.")

            if not target or target == "ALL":
                targets = list(room["players"].values())
                target_label = "TODOS"
            else:
                slot = room["players"].get(target)
                if slot is None:
                    raise ValueError(f"Jogador '{target}' não encontrado na sala {code}.")
                targets = [slot]
                target_label = slot["player_name"]

            if cmd_spec["kind"] == "clear_trail":
                for slot in targets:
                    slot["trail"].clear()
                self._log_locked(room, f"Rastro limpo ({target_label})")
                return {"seq": 0, "kind": "clear_trail", "value": "", "message": "", "target": target_label}

            last_cmd = {"seq": 0, "kind": cmd_spec["kind"], "value": cmd_spec["value"], "message": cmd_spec["message"]}
            for slot in targets:
                slot["copilot_seq"] += 1
                slot["copilot_cmd"] = {
                    "seq": slot["copilot_seq"],
                    "kind": cmd_spec["kind"],
                    "value": cmd_spec["value"],
                    "message": cmd_spec["message"],
                }
                last_cmd = dict(slot["copilot_cmd"])
            self._log_locked(room, f'Co-Pilot [{target_label}] → {cmd_spec["desc"]}')
            return last_cmd

    def list_rooms(self):
        with self._lock:
            return [self._room_summary_locked(room) for room in self._rooms.values()]

    def room_snapshot(self, room_code, flight_state):
        code = str(room_code or "").strip().upper()
        with self._lock:
            room = self._rooms.get(code)
            if room is None:
                return None
            now = time.monotonic()
            players_out = []
            primary = None
            any_online = False
            best_age = None
            for pid, slot in room["players"].items():
                rx = slot["last_rx"]
                p_online = rx > 0.0 and (now - rx) <= self._online_ttl_s
                p_age = round((now - rx) * 1000) if rx > 0.0 else None
                if p_online:
                    any_online = True
                    if best_age is None or (p_age is not None and p_age < best_age):
                        best_age = p_age
                entry = {
                    "player_id": pid,
                    "player_name": slot["player_name"],
                    "avatar_id": slot["avatar_id"],
                    "color": slot["color"],
                    "online": p_online,
                    "age_ms": p_age,
                    "latest": dict(slot["latest"]),
                    "trail": list(slot["trail"]),
                    "copilot": dict(slot["copilot_cmd"]),
                }
                players_out.append(entry)
                if primary is None or (p_online and not primary["online"]):
                    primary = entry

            return {
                "online": any_online,
                "age_ms": best_age,
                "room_code": room["code"],
                "room_name": room["name"],
                "world_id": room["world_id"],
                "players": players_out,
                "latest": dict(primary["latest"]) if primary else {},
                "trail": list(primary["trail"]) if primary else [],
                "events": list(room["events"])[-20:][::-1],
                "copilot": dict(primary["copilot"]) if primary else {"seq": 0, "kind": "", "value": "", "message": ""},
                "flight_state": flight_state,
                "world": telemetry.WORLD_MAP,
            }
