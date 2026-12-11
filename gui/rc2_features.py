"""Full DJI RC 2 (RC331) feature controller, stick-mode mapping, CSC, and passive DUML inspector."""
import json
import os
import time
from pathlib import Path

STICK_MODES = ("mode1", "mode2", "mode3")
FLIGHT_MODES = ("CINE", "NORMAL", "SPORT")
OPS_SCENARIOS = (
    "LIVRE",
    "INSPECAO_FOTO",
    "VENTO_RTH",
    "FALHA_GNSS",
    "BATERIA_CRITICA",
    "VLOS_NOSE_IN",
)
FAILSAFE_ACTIONS = ("RTH", "HOVER", "LAND")
CAMERA_MODES = ("PHOTO", "VIDEO")
PHOTO_INTERVALS = (0, 2, 5)
RC2_ACTIONS = (
    "none",
    "gimbal_recenter_90",
    "cycle_camera",
    "toggle_hud",
    "flight_pause",
    "toggle_rth",
    "set_home",
    "take_photo",
    "toggle_record",
    "toggle_photo_interval",
    "toggle_camera_mode",
    "cycle_mode",
    "zoom_reset",
    "create_room",
)
DEFAULT_C1_ACTION = "gimbal_recenter_90"
DEFAULT_C2_ACTION = "cycle_camera"
DIAL_TRIGGER_MODES = ("flick", "immediate", "off")
DIAL_FLICK_MAX_S = 0.45
DUAL_DIAL_HOLD_S = 0.45
DEFAULT_DIAL_BINDINGS = {
    "dial_l_neg": "toggle_rth",
    "dial_l_pos": "flight_pause",
    "dial_r_neg": "toggle_record",
    "dial_r_pos": "take_photo",
}
PHYSICAL_CONTROLS = (
    "flight_mode",
    "flight_pause",
    "rth",
    "record",
    "focus",
    "shutter",
    "c1",
    "c2",
)
DIAL_BINDING_KEYS = ("dial_l_neg", "dial_l_pos", "dial_r_neg", "dial_r_pos")

_CONFIG_DIR = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "rc2-joystick"
DEFAULT_BUTTON_MAP_PATH = _CONFIG_DIR / "button_map.json"
DEFAULT_RC2_PREFS_PATH = _CONFIG_DIR / "rc2_prefs.json"

_KNOWN_MODELS = {
    "rc331": "DJI RC 2 (RC331)",
    "rc330": "DJI RC (RC330)",
    "rc231": "DJI RC-N1 (RC231)",
}


def remap_axes(axes_by_channel, stick_mode="mode2"):
    """Remap physical RC stick axes according to Mode 1, Mode 2 (default), or Mode 3."""
    if stick_mode not in STICK_MODES:
        raise ValueError(f"Unsupported stick mode: {stick_mode!r}")

    out = dict(axes_by_channel)
    roll = float(axes_by_channel.get("roll", 0.0))
    pitch = float(axes_by_channel.get("pitch", 0.0))
    throttle = float(axes_by_channel.get("throttle", -1.0))
    yaw = float(axes_by_channel.get("yaw", 0.0))

    if stick_mode == "mode1":
        out["pitch"] = throttle
        out["throttle"] = pitch
    elif stick_mode == "mode3":
        out["roll"] = yaw
        out["yaw"] = roll
        out["pitch"] = throttle
        out["throttle"] = pitch
    return out


class CSCDetector:
    """Detects DJI Combination Stick Command (both sticks down-in or down-out) held for hold_s."""

    def __init__(self, hold_s=0.65, threshold=0.58):
        self.hold_s = float(hold_s)
        self.threshold = float(threshold)
        self._started_at = None
        self._latched = False

    def reset(self):
        self._started_at = None
        self._latched = False

    def in_csc_position(self, axes):
        th = self.threshold
        roll = float(axes.get("roll", 0.0))
        pitch = float(axes.get("pitch", 0.0))
        throttle = float(axes.get("throttle", 0.0))
        yaw = float(axes.get("yaw", 0.0))
        down_in = throttle <= -th and pitch <= -th and yaw >= th and roll <= -th
        down_out = throttle <= -th and pitch <= -th and yaw <= -th and roll >= th
        return down_in or down_out

    def update(self, axes, now=None):
        """Return (progress_0_to_1, triggered_bool)."""
        ts = time.monotonic() if now is None else float(now)
        if not self.in_csc_position(axes):
            self._started_at = None
            self._latched = False
            return 0.0, False

        if self._latched:
            return 1.0, False

        if self._started_at is None:
            self._started_at = ts
            return 0.0, False

        elapsed = max(0.0, ts - self._started_at)
        progress = min(1.0, elapsed / self.hold_s) if self.hold_s > 0 else 1.0
        if elapsed >= self.hold_s:
            self._latched = True
            return 1.0, True
        return progress, False


class PassivePacketInspector:
    """Inspects unsolicited DUML packets (e.g. 00/81, 00/82, 09/43) and optional button_map.json."""

    MAX_COMMANDS = 64

    def __init__(self, button_map_path=None):
        self.button_map_path = Path(button_map_path) if button_map_path is not None else DEFAULT_BUTTON_MAP_PATH
        self.model_code = None
        self.model_name = None
        self.seen_commands = {}
        self.total_other_packets = 0
        self.rules = []
        self.button_map_loaded = False
        self.load_button_map(self.button_map_path)

    def load_button_map(self, path=None):
        target = Path(path) if path is not None else self.button_map_path
        self.button_map_path = target
        self.rules = []
        self.button_map_loaded = False
        if not target.is_file():
            return False
        try:
            data = json.loads(target.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return False
        raw_rules = data.get("rules") if isinstance(data, dict) else None
        if not isinstance(raw_rules, list):
            return False
        valid_rules = []
        for rule in raw_rules:
            if not isinstance(rule, dict):
                continue
            ctrl = rule.get("control")
            cmd = rule.get("cmd")
            offset = rule.get("offset")
            mode = rule.get("mode", "bitmask")
            if ctrl not in PHYSICAL_CONTROLS or not isinstance(cmd, str) or not isinstance(offset, int) or offset < 0:
                continue
            if mode == "bitmask":
                mask = rule.get("mask")
                if not isinstance(mask, int) or mask <= 0 or mask > 255:
                    continue
                valid_rules.append({
                    "control": ctrl,
                    "cmd": cmd.lower(),
                    "offset": offset,
                    "mode": "bitmask",
                    "mask": mask,
                    "active_low": bool(rule.get("active_low", False)),
                })
            elif mode == "enum":
                values = rule.get("values")
                mask = rule.get("mask", 255)
                if not isinstance(values, dict) or not isinstance(mask, int) or mask <= 0 or mask > 255:
                    continue
                valid_rules.append({
                    "control": ctrl,
                    "cmd": cmd.lower(),
                    "offset": offset,
                    "mode": "enum",
                    "mask": mask,
                    "values": {str(k): v for k, v in values.items()},
                })
        self.rules = valid_rules
        self.button_map_loaded = True
        return True

    def observe(self, pkt):
        """Record passive DUML metadata and decode any matching button_map rules."""
        cmd_key = f"{pkt.cmd_set:02x}/{pkt.cmd_id:02x}"
        self.total_other_packets += 1
        payload = bytes(pkt.payload)
        if cmd_key in self.seen_commands or len(self.seen_commands) < self.MAX_COMMANDS:
            prev = self.seen_commands.get(cmd_key)
            count = (prev["count"] + 1) if prev else 1
            self.seen_commands[cmd_key] = {
                "count": count,
                "last_len": len(payload),
                "last_hex": payload[:32].hex(" "),
                "sender": f"{pkt.sender:02x}",
                "receiver": f"{pkt.receiver:02x}",
            }

        if cmd_key in ("00/81", "00/82") and payload:
            prefix = payload.split(b"\x00", 1)[0]
            try:
                text = prefix.decode("ascii").strip().lower()
            except UnicodeDecodeError:
                text = ""
            if text and text.isalnum():
                self.model_code = text
                self.model_name = _KNOWN_MODELS.get(text, f"DJI ({text.upper()})")

        decoded = {}
        for rule in self.rules:
            if rule["cmd"] != cmd_key:
                continue
            off = rule["offset"]
            if off >= len(payload):
                continue
            byte_val = payload[off]
            if rule["mode"] == "bitmask":
                pressed = bool(byte_val & rule["mask"])
                if rule["active_low"]:
                    pressed = not pressed
                decoded[rule["control"]] = pressed
            elif rule["mode"] == "enum":
                masked = str(byte_val & rule["mask"])
                if masked in rule["values"]:
                    decoded[rule["control"]] = rule["values"][masked]
        return decoded

    def snapshot(self):
        return {
            "model_code": self.model_code,
            "model_name": self.model_name or "DJI RC 2 (aguardando 00/81)",
            "total_other_packets": self.total_other_packets,
            "seen_commands": dict(self.seen_commands),
            "button_map_loaded": self.button_map_loaded,
            "button_map_path": str(self.button_map_path),
            "rule_count": len(self.rules),
        }


class RC2FeatureController:
    """Manages full DJI RC 2 operational state, custom bindings, CSC, and passive telemetry."""

    def __init__(self, stick_mode="mode2", prefs_path=None, button_map_path=None, load_saved_prefs=False):
        self.prefs_path = Path(prefs_path) if prefs_path is not None else DEFAULT_RC2_PREFS_PATH
        self.inspector = PassivePacketInspector(button_map_path=button_map_path)
        self.csc = CSCDetector()

        self.stick_mode = "mode2"
        self.flight_mode = "NORMAL"
        self.flight_mode_seq = 0
        self.flight_pause_seq = 0
        self.rth_active = False
        self.rth_seq = 0
        self.rth_altitude_m = 20.0
        self.recording = False
        self.record_seq = 0
        self.record_started_monotonic = None
        self.focus_locked = False
        self.photo_count = 0
        self.photo_seq = 0
        self.shutter_seq = 0
        self.c1_action = DEFAULT_C1_ACTION
        self.c2_action = DEFAULT_C2_ACTION
        self.c1_seq = 0
        self.c2_seq = 0
        self.gimbal_preset = "center"
        self.gimbal_preset_seq = 0
        self.camera_seq = 0
        self.hud_seq = 0
        self.zoom_reset_seq = 0
        self.arm_seq = 0
        self.reset_seq = 0
        self.csc_active = False
        self.csc_progress = 0.0
        self.csc_seq = 0
        self.set_home_seq = 0
        self.camera_mode = "PHOTO"
        self.camera_mode_seq = 0
        self.photo_interval_s = 0
        self.photo_interval_seq = 0
        self.scenario = "LIVRE"
        self.scenario_seq = 0
        self.wind_level = 0
        self.wind_speed_ms = None
        self.wind_dir_deg = 45.0
        self.wind_seq = 0
        self.gnss_enabled = True
        self.gnss_seq = 0
        self.apas_enabled = True
        self.apas_seq = 0
        self.failsafe_action = "RTH"
        self.failsafe_seq = 0
        self.signal_loss_seq = 0
        self.battery_override_pct = None
        self.battery_seq = 0
        self.dial_trigger_mode = "flick"
        self.dial_bindings = dict(DEFAULT_DIAL_BINDINGS)
        self._prev_dial_buttons = [False, False, False, False]
        self._dial_pressed_at = [None, None, None, None]
        self.quick_menu_seq = 0
        self.quick_menu_progress = 0.0
        self.create_room_seq = 0
        self._dual_dial_started_at = None
        self._dual_dial_latched = False
        self._suppress_single_until_neutral = False

        self.physical_buttons = {
            "flight_mode": None,
            "flight_pause": False,
            "rth": False,
            "record": False,
            "focus": False,
            "shutter": False,
            "c1": False,
            "c2": False,
        }

        if load_saved_prefs:
            self.load_prefs()
        if stick_mode is not None:
            if stick_mode not in STICK_MODES:
                raise ValueError(f"Unsupported stick mode: {stick_mode!r}")
            self.stick_mode = stick_mode

    def load_prefs(self, path=None):
        target = Path(path) if path is not None else self.prefs_path
        if not target.is_file():
            return False
        try:
            data = json.loads(target.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return False
        if not isinstance(data, dict):
            return False
        if data.get("stick_mode") in STICK_MODES:
            self.stick_mode = data["stick_mode"]
        if isinstance(data.get("rth_altitude_m"), (int, float)):
            self.rth_altitude_m = max(5.0, min(120.0, float(data["rth_altitude_m"])))
        if data.get("c1_action") in RC2_ACTIONS:
            self.c1_action = data["c1_action"]
        if data.get("c2_action") in RC2_ACTIONS:
            self.c2_action = data["c2_action"]
        if data.get("failsafe_action") in FAILSAFE_ACTIONS:
            self.failsafe_action = data["failsafe_action"]
        if data.get("dial_trigger_mode") in DIAL_TRIGGER_MODES:
            self.dial_trigger_mode = data["dial_trigger_mode"]
        raw_bindings = data.get("dial_bindings")
        if isinstance(raw_bindings, dict):
            for k in DIAL_BINDING_KEYS:
                if raw_bindings.get(k) in RC2_ACTIONS:
                    self.dial_bindings[k] = raw_bindings[k]
        return True

    def save_prefs(self, path=None):
        target = Path(path) if path is not None else self.prefs_path
        target.parent.mkdir(parents=True, exist_ok=True)
        payload = {
            "stick_mode": self.stick_mode,
            "rth_altitude_m": self.rth_altitude_m,
            "c1_action": self.c1_action,
            "c2_action": self.c2_action,
            "failsafe_action": self.failsafe_action,
            "dial_trigger_mode": self.dial_trigger_mode,
            "dial_bindings": dict(self.dial_bindings),
        }
        target.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
        return target

    def _trigger_action(self, action, now=None):
        ts = time.monotonic() if now is None else float(now)
        if action == "none":
            return
        if action == "flight_pause":
            self.rth_active = False
            self.flight_pause_seq += 1
        elif action == "toggle_rth":
            self.rth_active = not self.rth_active
            self.rth_seq += 1
        elif action == "set_home":
            self.set_home_seq += 1
        elif action == "take_photo":
            self.camera_mode = "PHOTO"
            self.photo_count += 1
            self.photo_seq += 1
        elif action == "toggle_record":
            self.camera_mode = "VIDEO"
            self.recording = not self.recording
            self.record_started_monotonic = ts if self.recording else None
            self.record_seq += 1
        elif action == "toggle_photo_interval":
            idx = PHOTO_INTERVALS.index(self.photo_interval_s)
            self.photo_interval_s = PHOTO_INTERVALS[(idx + 1) % len(PHOTO_INTERVALS)]
            self.photo_interval_seq += 1
        elif action == "toggle_camera_mode":
            self.camera_mode = "VIDEO" if self.camera_mode == "PHOTO" else "PHOTO"
            self.camera_mode_seq += 1
        elif action == "cycle_mode":
            idx = FLIGHT_MODES.index(self.flight_mode)
            self.flight_mode = FLIGHT_MODES[(idx + 1) % len(FLIGHT_MODES)]
            self.flight_mode_seq += 1
        elif action == "gimbal_recenter_90":
            self.gimbal_preset = "nadir" if self.gimbal_preset == "center" else "center"
            self.gimbal_preset_seq += 1
        elif action == "cycle_camera":
            self.camera_seq += 1
        elif action == "toggle_hud":
            self.hud_seq += 1
        elif action == "zoom_reset":
            self.zoom_reset_seq += 1
        elif action == "create_room":
            self.create_room_seq += 1

    def apply_control(self, payload, now=None):
        """Validate and apply control mutations or pulse actions from HTTP/UI or physical buttons."""
        if not isinstance(payload, dict) or not payload:
            raise ValueError("Control payload must be a non-empty JSON object")

        allowed_keys = {
            "stick_mode",
            "flight_mode",
            "rth_altitude_m",
            "c1_action",
            "c2_action",
            "dial_trigger_mode",
            "dial_bindings",
            "focus_locked",
            "camera_mode",
            "photo_interval_s",
            "scenario",
            "wind_level",
            "wind_speed_ms",
            "wind_dir_deg",
            "gnss_enabled",
            "apas_enabled",
            "failsafe_action",
            "battery_override_pct",
            "action",
            "save_prefs",
        }
        unknown = set(payload.keys()) - allowed_keys
        if unknown:
            raise ValueError(f"Unsupported control keys: {', '.join(sorted(unknown))}")

        ts = time.monotonic() if now is None else float(now)

        if "stick_mode" in payload:
            mode = payload["stick_mode"]
            if mode not in STICK_MODES:
                raise ValueError(f"Invalid stick_mode {mode!r}; expected one of {STICK_MODES}")
            self.stick_mode = mode

        if "flight_mode" in payload:
            fmode = str(payload["flight_mode"]).upper()
            if fmode not in FLIGHT_MODES:
                raise ValueError(f"Invalid flight_mode {fmode!r}; expected one of {FLIGHT_MODES}")
            if fmode != self.flight_mode:
                self.flight_mode = fmode
            self.flight_mode_seq += 1

        if "rth_altitude_m" in payload:
            alt = payload["rth_altitude_m"]
            if isinstance(alt, bool) or not isinstance(alt, (int, float)):
                raise ValueError("rth_altitude_m must be a number")
            if not 5.0 <= float(alt) <= 120.0:
                raise ValueError("rth_altitude_m must be between 5 and 120 meters")
            self.rth_altitude_m = round(float(alt), 1)

        if "c1_action" in payload:
            act = payload["c1_action"]
            if act not in RC2_ACTIONS:
                raise ValueError(f"Invalid c1_action {act!r}")
            self.c1_action = act

        if "c2_action" in payload:
            act = payload["c2_action"]
            if act not in RC2_ACTIONS:
                raise ValueError(f"Invalid c2_action {act!r}")
            self.c2_action = act

        if "dial_trigger_mode" in payload:
            dtm = payload["dial_trigger_mode"]
            if dtm not in DIAL_TRIGGER_MODES:
                raise ValueError(f"Invalid dial_trigger_mode {dtm!r}; expected one of {DIAL_TRIGGER_MODES}")
            self.dial_trigger_mode = dtm
            self._dial_pressed_at = [None, None, None, None]

        if "dial_bindings" in payload:
            bindings = payload["dial_bindings"]
            if not isinstance(bindings, dict):
                raise ValueError("dial_bindings must be an object")
            for k, act in bindings.items():
                if k not in DIAL_BINDING_KEYS:
                    raise ValueError(f"Invalid dial_bindings key {k!r}")
                if act not in RC2_ACTIONS:
                    raise ValueError(f"Invalid dial action {act!r} for {k}")
                self.dial_bindings[k] = act

        if "focus_locked" in payload:
            if not isinstance(payload["focus_locked"], bool):
                raise ValueError("focus_locked must be boolean")
            self.focus_locked = payload["focus_locked"]

        if "camera_mode" in payload:
            cmode = str(payload["camera_mode"]).upper()
            if cmode not in CAMERA_MODES:
                raise ValueError(f"Invalid camera_mode {cmode!r}; expected {CAMERA_MODES}")
            self.camera_mode = cmode
            self.camera_mode_seq += 1

        if "photo_interval_s" in payload:
            interval = payload["photo_interval_s"]
            if isinstance(interval, bool) or not isinstance(interval, int) or interval not in PHOTO_INTERVALS:
                raise ValueError(f"photo_interval_s must be one of {PHOTO_INTERVALS}")
            self.photo_interval_s = interval
            self.photo_interval_seq += 1

        if "scenario" in payload:
            scen = str(payload["scenario"]).upper()
            if scen not in OPS_SCENARIOS:
                raise ValueError(f"Invalid scenario {scen!r}; expected {OPS_SCENARIOS}")
            self.scenario = scen
            self.scenario_seq += 1

        if "wind_level" in payload:
            wl = payload["wind_level"]
            if isinstance(wl, bool) or not isinstance(wl, int) or not 0 <= wl <= 3:
                raise ValueError("wind_level must be an integer between 0 and 3")
            self.wind_level = wl
            if "wind_speed_ms" not in payload:
                self.wind_speed_ms = None
            self.wind_seq += 1

        if "wind_speed_ms" in payload:
            ws = payload["wind_speed_ms"]
            if isinstance(ws, bool) or not isinstance(ws, (int, float)) or not 0.0 <= float(ws) <= 25.0:
                raise ValueError("wind_speed_ms must be between 0 and 25")
            val_ws = round(float(ws), 1)
            self.wind_speed_ms = val_ws
            if val_ws <= 0.05:
                self.wind_level = 0
            elif val_ws <= 5.5:
                self.wind_level = 1
            elif val_ws <= 10.0:
                self.wind_level = 2
            else:
                self.wind_level = 3
            self.wind_seq += 1

        if "wind_dir_deg" in payload:
            wd = payload["wind_dir_deg"]
            if isinstance(wd, bool) or not isinstance(wd, (int, float)):
                raise ValueError("wind_dir_deg must be a number")
            self.wind_dir_deg = round(float(wd) % 360.0, 1)
            self.wind_seq += 1

        if "gnss_enabled" in payload:
            if not isinstance(payload["gnss_enabled"], bool):
                raise ValueError("gnss_enabled must be boolean")
            self.gnss_enabled = payload["gnss_enabled"]
            self.gnss_seq += 1

        if "apas_enabled" in payload:
            if not isinstance(payload["apas_enabled"], bool):
                raise ValueError("apas_enabled must be boolean")
            self.apas_enabled = payload["apas_enabled"]
            self.apas_seq += 1

        if "failsafe_action" in payload:
            fa = str(payload["failsafe_action"]).upper()
            if fa not in FAILSAFE_ACTIONS:
                raise ValueError(f"Invalid failsafe_action {fa!r}; expected {FAILSAFE_ACTIONS}")
            self.failsafe_action = fa
            self.failsafe_seq += 1

        if "battery_override_pct" in payload:
            bp = payload["battery_override_pct"]
            if bp is not None:
                if isinstance(bp, bool) or not isinstance(bp, (int, float)) or not 0.0 <= float(bp) <= 100.0:
                    raise ValueError("battery_override_pct must be between 0 and 100")
                self.battery_override_pct = round(float(bp), 1)
                self.battery_seq += 1
            else:
                self.battery_override_pct = None

        if "action" in payload:
            action = payload["action"]
            if action == "flight_pause":
                self._trigger_action("flight_pause", now=ts)
            elif action == "toggle_rth":
                self._trigger_action("toggle_rth", now=ts)
            elif action == "cancel_rth":
                if self.rth_active:
                    self.rth_active = False
                    self.rth_seq += 1
            elif action == "take_photo":
                self._trigger_action("take_photo", now=ts)
            elif action == "toggle_record":
                self._trigger_action("toggle_record", now=ts)
            elif action == "toggle_focus":
                self.focus_locked = not self.focus_locked
            elif action == "press_c1":
                self.c1_seq += 1
                self._trigger_action(self.c1_action, now=ts)
            elif action == "press_c2":
                self.c2_seq += 1
                self._trigger_action(self.c2_action, now=ts)
            elif action == "gimbal_center":
                self.gimbal_preset = "center"
                self.gimbal_preset_seq += 1
            elif action == "gimbal_nadir":
                self.gimbal_preset = "nadir"
                self.gimbal_preset_seq += 1
            elif action == "gimbal_recenter_90":
                self._trigger_action("gimbal_recenter_90", now=ts)
            elif action == "zoom_reset":
                self.zoom_reset_seq += 1
            elif action == "toggle_arm":
                self.arm_seq += 1
            elif action == "reset_drone":
                self.rth_active = False
                self.reset_seq += 1
            elif action == "cycle_mode":
                self._trigger_action("cycle_mode", now=ts)
            elif action == "cycle_camera":
                self._trigger_action("cycle_camera", now=ts)
            elif action == "toggle_hud":
                self._trigger_action("toggle_hud", now=ts)
            elif action == "set_home":
                self._trigger_action("set_home", now=ts)
            elif action == "toggle_photo_interval":
                self._trigger_action("toggle_photo_interval", now=ts)
            elif action == "toggle_camera_mode":
                self._trigger_action("toggle_camera_mode", now=ts)
            elif action == "inject_signal_loss":
                self.signal_loss_seq += 1
            elif action == "create_room":
                self._trigger_action("create_room", now=ts)
            else:
                raise ValueError(f"Unknown action {action!r}")

        if payload.get("save_prefs"):
            self.save_prefs()

        return self.snapshot(now=ts)

    def observe_sample(self, axes, buttons_pressed, now=None):
        """Update CSC detection, dual-dial Quick Menu chord, and single-dial bindings."""
        ts = time.monotonic() if now is None else float(now)
        progress, triggered = self.csc.update(axes, now=ts)
        self.csc_progress = round(progress, 3)
        self.csc_active = progress > 0.0
        if triggered:
            self.csc_seq += 1

        pressed = [bool(p) for p in list(buttons_pressed or [])[:4]]
        while len(pressed) < 4:
            pressed.append(False)

        left_ext = pressed[0] or pressed[1]
        right_ext = pressed[2] or pressed[3]
        any_ext = left_ext or right_ext
        both_ext = left_ext and right_ext

        if both_ext:
            self._suppress_single_until_neutral = True
            self._dial_pressed_at = [None, None, None, None]
            if not self._dual_dial_latched:
                if self._dual_dial_started_at is None:
                    self._dual_dial_started_at = ts
                    self.quick_menu_progress = 0.0
                else:
                    elapsed = max(0.0, ts - self._dual_dial_started_at)
                    self.quick_menu_progress = round(
                        min(1.0, elapsed / DUAL_DIAL_HOLD_S) if DUAL_DIAL_HOLD_S > 0 else 1.0,
                        3,
                    )
                    if elapsed >= DUAL_DIAL_HOLD_S:
                        self._dual_dial_latched = True
                        self.quick_menu_progress = 1.0
                        self.quick_menu_seq += 1
        else:
            self._dual_dial_started_at = None
            self.quick_menu_progress = 0.0
            self._dual_dial_latched = False
            if not any_ext:
                self._suppress_single_until_neutral = False

        mode = self.dial_trigger_mode
        if mode == "off" or self._suppress_single_until_neutral:
            self._prev_dial_buttons = list(pressed)
            self._dial_pressed_at = [None, None, None, None]
            return

        for idx, key in enumerate(DIAL_BINDING_KEYS):
            cur = pressed[idx]
            prev = self._prev_dial_buttons[idx]
            act = self.dial_bindings.get(key, "none")
            if mode == "immediate":
                if cur and not prev and act != "none":
                    self._trigger_action(act, now=ts)
            else:  # flick: fire on release if held < DIAL_FLICK_MAX_S
                if cur and not prev:
                    self._dial_pressed_at[idx] = ts
                elif not cur and prev:
                    started = self._dial_pressed_at[idx]
                    self._dial_pressed_at[idx] = None
                    if started is not None and 0.0 <= (ts - started) < DIAL_FLICK_MAX_S and act != "none":
                        self._trigger_action(act, now=ts)
            self._prev_dial_buttons[idx] = cur

    def observe_duml_packet(self, pkt, now=None):
        """Process unsolicited DUML packets and translate any mapped physical controls."""
        ts = time.monotonic() if now is None else float(now)
        decoded = self.inspector.observe(pkt)
        for ctrl, val in decoded.items():
            prev = self.physical_buttons.get(ctrl)
            self.physical_buttons[ctrl] = val
            if ctrl == "flight_mode" and val in FLIGHT_MODES and val != prev:
                if val != self.flight_mode:
                    self.flight_mode = val
                    self.flight_mode_seq += 1
            elif isinstance(val, bool) and val and not prev:
                if ctrl == "flight_pause":
                    self._trigger_action("flight_pause", now=ts)
                elif ctrl == "rth":
                    self._trigger_action("toggle_rth", now=ts)
                elif ctrl == "record":
                    self._trigger_action("toggle_record", now=ts)
                elif ctrl == "shutter":
                    self.shutter_seq += 1
                    self._trigger_action("take_photo", now=ts)
                elif ctrl == "focus":
                    self.focus_locked = True
                elif ctrl == "c1":
                    self.c1_seq += 1
                    self._trigger_action(self.c1_action, now=ts)
                elif ctrl == "c2":
                    self.c2_seq += 1
                    self._trigger_action(self.c2_action, now=ts)
            elif ctrl == "focus" and isinstance(val, bool) and not val and prev:
                self.focus_locked = False
        return decoded

    def reset_failsafe(self):
        self.csc.reset()
        self.csc_active = False
        self.csc_progress = 0.0
        self.focus_locked = False
        self._prev_dial_buttons = [False, False, False, False]
        self._dial_pressed_at = [None, None, None, None]
        self.quick_menu_progress = 0.0
        self._dual_dial_started_at = None
        self._dual_dial_latched = False
        self._suppress_single_until_neutral = False

    def snapshot(self, now=None):
        ts = time.monotonic() if now is None else float(now)
        record_elapsed_s = 0.0
        if self.recording and self.record_started_monotonic is not None:
            record_elapsed_s = round(max(0.0, ts - self.record_started_monotonic), 1)
        return {
            "stick_mode": self.stick_mode,
            "flight_mode": self.flight_mode,
            "flight_mode_seq": self.flight_mode_seq,
            "flight_pause_seq": self.flight_pause_seq,
            "rth_active": self.rth_active,
            "rth_seq": self.rth_seq,
            "rth_altitude_m": self.rth_altitude_m,
            "recording": self.recording,
            "record_seq": self.record_seq,
            "record_elapsed_s": record_elapsed_s,
            "focus_locked": self.focus_locked,
            "photo_count": self.photo_count,
            "photo_seq": self.photo_seq,
            "shutter_seq": self.shutter_seq,
            "c1_action": self.c1_action,
            "c2_action": self.c2_action,
            "c1_seq": self.c1_seq,
            "c2_seq": self.c2_seq,
            "gimbal_preset": self.gimbal_preset,
            "gimbal_preset_seq": self.gimbal_preset_seq,
            "camera_seq": self.camera_seq,
            "hud_seq": self.hud_seq,
            "zoom_reset_seq": self.zoom_reset_seq,
            "arm_seq": self.arm_seq,
            "reset_seq": self.reset_seq,
            "csc_active": self.csc_active,
            "csc_progress": self.csc_progress,
            "csc_seq": self.csc_seq,
            "set_home_seq": self.set_home_seq,
            "camera_mode": self.camera_mode,
            "camera_mode_seq": self.camera_mode_seq,
            "photo_interval_s": self.photo_interval_s,
            "photo_interval_seq": self.photo_interval_seq,
            "scenario": self.scenario,
            "scenario_seq": self.scenario_seq,
            "wind_level": self.wind_level,
            "wind_speed_ms": self.wind_speed_ms,
            "wind_dir_deg": self.wind_dir_deg,
            "wind_seq": self.wind_seq,
            "gnss_enabled": self.gnss_enabled,
            "gnss_seq": self.gnss_seq,
            "apas_enabled": self.apas_enabled,
            "apas_seq": self.apas_seq,
            "failsafe_action": self.failsafe_action,
            "failsafe_seq": self.failsafe_seq,
            "signal_loss_seq": self.signal_loss_seq,
            "battery_override_pct": self.battery_override_pct,
            "battery_seq": self.battery_seq,
            "dial_trigger_mode": self.dial_trigger_mode,
            "dial_bindings": dict(self.dial_bindings),
            "quick_menu_seq": self.quick_menu_seq,
            "quick_menu_progress": self.quick_menu_progress,
            "create_room_seq": self.create_room_seq,
            "physical_buttons": dict(self.physical_buttons),
        }

    def device_info_snapshot(self):
        return self.inspector.snapshot()
