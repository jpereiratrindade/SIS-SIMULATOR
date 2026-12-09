"""Bridge adapter connecting upstream dji-rc2-linux-joystick to the web monitor."""
import json
import sys
import threading
import time
from pathlib import Path

import usb.core
from evdev import ecodes as e

from gui import rc2_compat, rc2_features

AXIS_NAMES = {
    "roll": "ABS_X",
    "pitch": "ABS_Y",
    "throttle": "ABS_Z",
    "yaw": "ABS_RX",
    "left_dial": "ABS_RY",
    "right_dial": "ABS_RZ",
}

BUTTON_META = [
    (e.BTN_TRIGGER, "BTN_TRIGGER", "Dial L -"),
    (e.BTN_THUMB, "BTN_THUMB", "Dial L +"),
    (e.BTN_THUMB2, "BTN_THUMB2", "Dial R -"),
    (e.BTN_TOP, "BTN_TOP", "Dial R +"),
]


class BridgeState:
    """Thread-safe telemetry snapshot shared between the bridge loop and HTTP/SSE clients."""

    def __init__(self, engine, cal, nodes, target_rate, throttle_half, config_path, features=None):
        self._lock = threading.Lock()
        self._cond = threading.Condition(self._lock)
        self._seq = 0
        self._started_at = time.monotonic()
        self._rate_t = self._started_at
        self._rate_count = 0
        self._rate_hz = 0.0
        self._packets = 0
        self.engine = engine
        self.cal = cal
        self.nodes = list(nodes)
        self.target_rate = target_rate
        self.throttle_half = throttle_half
        self.config_path = str(config_path)
        self.has_calibration = Path(config_path).exists()
        self.features = features if features is not None else rc2_features.RC2FeatureController()

        self._last_status = "waiting"
        self._last_detail = "Aguardando DJI RC 2 (2ca3:1021)"
        self._last_raw = None
        self._last_js = None
        self._last_failsafe = True
        self._snapshot = self._build_snapshot(
            self._last_status, self._last_detail, None, None, failsafe=True
        )

    def _calibration_snapshot(self):
        return {
            ch: {
                "min": int(self.cal[ch]["min"]),
                "center": int(self.cal[ch]["center"]),
                "max": int(self.cal[ch]["max"]),
                "deadzone": float(self.cal[ch]["deadzone"]),
                "invert": bool(self.cal[ch]["invert"]),
            }
            for ch in self.engine.rc2link.CHANNELS
        }

    def _build_snapshot(self, status, detail, raw, js, failsafe):
        channels = {}
        for i, ch in enumerate(self.engine.rc2link.CHANNELS):
            norm = js.axes[ch] if js is not None else (-1.0 if ch == "throttle" else 0.0)
            c = self.cal[ch]
            channels[ch] = {
                "axis": AXIS_NAMES[ch],
                "raw": raw[i] if raw is not None else None,
                "norm": round(norm, 4),
                "out": self.engine.rc2_joystick.to_output(norm),
                "min": c["min"],
                "center": c["center"],
                "max": c["max"],
            }
        buttons = [
            {
                "index": idx,
                "code": code_name,
                "label": label,
                "pressed": bool(js.pressed[code]) if js is not None else False,
            }
            for idx, (code, code_name, label) in enumerate(BUTTON_META)
        ]
        return {
            "status": status,
            "connected": status == "connected",
            "failsafe": failsafe,
            "detail": detail,
            "rate_hz": round(self._rate_hz, 1),
            "target_rate": self.target_rate,
            "throttle_half": self.throttle_half,
            "packets": self._packets,
            "uptime_s": round(time.monotonic() - self._started_at, 1),
            "device_nodes": self.nodes,
            "config_path": self.config_path,
            "has_calibration": self.has_calibration,
            "engine_root": str(self.engine.root),
            "channels": channels,
            "buttons": buttons,
            "calibration": self._calibration_snapshot(),
            "rc2": self.features.snapshot(),
            "device_info": self.features.device_info_snapshot(),
        }

    def _refresh_locked(self):
        self._snapshot = self._build_snapshot(
            self._last_status,
            self._last_detail,
            self._last_raw,
            self._last_js,
            failsafe=self._last_failsafe,
        )
        self._seq += 1
        self._cond.notify_all()
        return self._snapshot

    def set_status(self, status, detail, js, failsafe=True):
        with self._cond:
            if status != "connected":
                self._rate_count = 0
                self._rate_hz = 0.0
                self._rate_t = time.monotonic()
            if failsafe:
                self.features.reset_failsafe()
            self._last_status = status
            self._last_detail = detail
            self._last_raw = None
            self._last_js = js
            self._last_failsafe = failsafe
            self._refresh_locked()

    def update_sample(self, raw, js):
        now = time.monotonic()
        with self._cond:
            self._packets += 1
            self._rate_count += 1
            dt = now - self._rate_t
            if dt >= 0.5:
                self._rate_hz = self._rate_count / dt
                self._rate_count = 0
                self._rate_t = now

            if js is not None:
                mapped = rc2_features.remap_axes(js.axes, self.features.stick_mode)
                if self.features.stick_mode != "mode2":
                    for ch in ("roll", "pitch", "throttle", "yaw"):
                        js.axes[ch] = mapped[ch]
                        if hasattr(js, "_axis") and hasattr(js, "ui"):
                            js._axis(ch, mapped[ch])
                    if hasattr(js, "ui"):
                        js.ui.syn()
                btn_states = [bool(js.pressed.get(code, False)) for code, _, _ in BUTTON_META]
                self.features.observe_sample(mapped, btn_states, now=now)

            self._last_status = "connected"
            self._last_detail = "RC 2 conectado"
            self._last_raw = raw
            self._last_js = js
            self._last_failsafe = False
            self._refresh_locked()

    def apply_control(self, payload):
        with self._cond:
            self.features.apply_control(payload)
            return self._refresh_locked()

    def update_calibration(self, payload):
        if not isinstance(payload, dict):
            raise ValueError("Calibration payload must be a JSON object")
        save = bool(payload.get("save", False))
        reset = bool(payload.get("reset", False))
        channels_in = payload.get("channels")

        with self._cond:
            rc2_js = self.engine.rc2_joystick
            rc2link = self.engine.rc2link
            if reset:
                for ch in rc2link.CHANNELS:
                    self.cal[ch].update(
                        min=rc2link.RAW_MIN,
                        center=rc2link.RAW_CENTER,
                        max=rc2link.RAW_MAX,
                        deadzone=rc2_js.DEADZONES[ch],
                        invert=False,
                    )
            if channels_in is not None:
                if not isinstance(channels_in, dict):
                    raise ValueError("'channels' must be an object")
                for ch, updates in channels_in.items():
                    if ch not in self.cal:
                        raise ValueError(f"Unknown channel {ch!r}")
                    if not isinstance(updates, dict):
                        raise ValueError(f"Channel {ch} update must be an object")
                    if "deadzone" in updates:
                        dz = updates["deadzone"]
                        if isinstance(dz, bool) or not isinstance(dz, (int, float)):
                            raise ValueError(f"Invalid deadzone for {ch}")
                        if not 0.0 <= float(dz) < 0.5:
                            raise ValueError(f"deadzone for {ch} must be in [0, 0.5)")
                    if "invert" in updates and not isinstance(updates["invert"], bool):
                        raise ValueError(f"invert for {ch} must be boolean")

                for ch, updates in channels_in.items():
                    if "deadzone" in updates:
                        self.cal[ch]["deadzone"] = round(float(updates["deadzone"]), 4)
                    if "invert" in updates:
                        self.cal[ch]["invert"] = bool(updates["invert"])

            if save:
                cfg_path = Path(self.config_path)
                cfg_path.parent.mkdir(parents=True, exist_ok=True)
                cfg_path.write_text(json.dumps(self.cal, indent=2) + "\n", encoding="utf-8")
                self.has_calibration = True

            return self._refresh_locked()

    def observe_duml_packet(self, pkt):
        with self._cond:
            self.features.observe_duml_packet(pkt)
            return self._refresh_locked()

    def snapshot(self):
        with self._lock:
            return self._seq, self._snapshot

    def wait_update(self, last_seq, timeout=0.5):
        with self._cond:
            if self._seq == last_seq:
                self._cond.wait(timeout=timeout)
            return self._seq, self._snapshot

    def notify_all(self):
        with self._cond:
            self._cond.notify_all()


def poll_sticks_with_inspector(engine, rc, rate, on_other_packet=None):
    """Yield raw channel tuples at up to `rate` Hz while forwarding non-stick DUML packets."""
    rc2_js = engine.rc2_joystick
    rc2link = engine.rc2link
    period = 1.0 / rate
    last_reply = time.monotonic()
    while True:
        t0 = time.monotonic()
        want = rc.send(rc2link.STICK_REQUEST).seq
        vals = None
        while vals is None and time.monotonic() - t0 < rc2_js.REPLY_TIMEOUT:
            for p in rc.packets(timeout_ms=20):
                if p.seq == want and rc2link.is_stick_reply(p):
                    vals = rc2link.stick_values(p)
                elif on_other_packet is not None:
                    on_other_packet(p)
        now = time.monotonic()
        if vals is not None:
            last_reply = now
            yield vals
        elif now - last_reply > rc2_js.LINK_TIMEOUT:
            raise rc2_js.LinkLost(f"no stick replies for {rc2_js.LINK_TIMEOUT:g} s")
        time.sleep(max(0.0, period - (time.monotonic() - t0)))


def run_bridge(engine, args, start_web_server=None):
    """Run the upstream virtual joystick bridge and optionally stream telemetry over HTTP/SSE."""
    rc2_js = engine.rc2_joystick
    rc2link = engine.rc2link

    cal = rc2_js.load_calibration(args.config)
    js = rc2_js.VirtualJoystick(cal, args.throttle_half)
    nodes = js.nodes()
    rc2_js.log(f"virtual joystick 'DJI RC 2 Joystick' at {', '.join(nodes) or '(device node not readable)'}")
    if not args.config.exists():
        rc2_js.log(
            f"no calibration file at {args.config}; using defaults "
            f"{rc2link.RAW_MIN}/{rc2link.RAW_CENTER}/{rc2link.RAW_MAX}"
        )

    features = rc2_features.RC2FeatureController(
        stick_mode=getattr(args, "stick_mode", None),
        load_saved_prefs=True,
    )
    state = BridgeState(
        engine=engine,
        cal=cal,
        nodes=nodes,
        target_rate=args.rate,
        throttle_half=args.throttle_half,
        config_path=args.config,
        features=features,
    )
    web_server = None
    debug = rc2_js.DebugView() if args.debug else None
    waiting = False
    try:
        if not args.no_web and start_web_server is not None:
            try:
                web_server = start_web_server(state, args.host, args.port)
            except OSError as exc:
                sys.exit(
                    f"Could not start web monitor on {args.host}:{args.port} ({exc}); "
                    "try another port with --port PORT"
                )
            rc2_js.log(f"web monitor at {web_server.url}")

        while True:
            try:
                rc = rc2_compat.open_rc2(engine)
            except rc2link.NotFound:
                if not waiting:
                    rc2_js.log("waiting for the RC 2 (2ca3:1021); plug it in and power it on")
                    waiting = True
                state.set_status("waiting", "Aguardando RC 2 (2ca3:1021)", js, failsafe=True)
                time.sleep(1)
                continue
            except usb.core.USBError as exc:
                rc2_js.log(f"RC 2 found but not usable yet ({exc}); retrying")
                state.set_status("retrying", f"USB ainda indisponível ({exc})", js, failsafe=True)
                time.sleep(2)
                continue

            waiting = False
            rc2_js.log("RC 2 connected")
            state.set_status("connected", "RC 2 conectado", js, failsafe=False)
            try:
                for raw in poll_sticks_with_inspector(
                    engine,
                    rc,
                    args.rate,
                    on_other_packet=state.observe_duml_packet,
                ):
                    js.update(raw)
                    state.update_sample(raw, js)
                    if debug:
                        debug.show(raw, js)
            except (usb.core.USBError, rc2_js.LinkLost) as exc:
                rc2_js.log(f"RC 2 link lost ({exc}); sticks centred, throttle at minimum")
                js.failsafe()
                state.set_status("link_lost", f"Link perdido ({exc})", js, failsafe=True)
            finally:
                js.failsafe()
                rc.close()
            time.sleep(1)
    except KeyboardInterrupt:
        rc2_js.log("stopping")
    finally:
        if web_server is not None:
            web_server.stop()
        js.close()
