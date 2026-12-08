"""Bridge adapter connecting upstream dji-rc2-linux-joystick to the web monitor."""
import sys
import threading
import time
from pathlib import Path

import usb.core
from evdev import ecodes as e

from gui import rc2_compat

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

    def __init__(self, engine, cal, nodes, target_rate, throttle_half, config_path):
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
        self._snapshot = self._build_snapshot(
            "waiting", "Aguardando DJI RC 2 (2ca3:1021)", None, None, failsafe=True
        )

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
        }

    def set_status(self, status, detail, js, failsafe=True):
        with self._cond:
            if status != "connected":
                self._rate_count = 0
                self._rate_hz = 0.0
                self._rate_t = time.monotonic()
            self._snapshot = self._build_snapshot(status, detail, None, js, failsafe=failsafe)
            self._seq += 1
            self._cond.notify_all()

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
            self._snapshot = self._build_snapshot("connected", "RC 2 conectado", raw, js, failsafe=False)
            self._seq += 1
            self._cond.notify_all()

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

    state = BridgeState(
        engine=engine,
        cal=cal,
        nodes=nodes,
        target_rate=args.rate,
        throttle_half=args.throttle_half,
        config_path=args.config,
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
                for raw in rc2_js.poll_sticks(rc, args.rate):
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
