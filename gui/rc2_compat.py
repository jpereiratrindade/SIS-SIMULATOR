"""Compatibility adapter for loading and opening the untouched upstream RC 2 engine."""
import importlib
import os
import sys
from dataclasses import dataclass
from pathlib import Path

import usb.backend.libusb1

DEFAULT_ENGINE_ROOT = Path(__file__).resolve().parents[2] / "dji-rc2-linux-joystick"
_ENGINE_MODULES = ("duml", "rc2link", "rc2_joystick")


@dataclass(frozen=True)
class UpstreamEngine:
    root: Path
    duml: object
    rc2link: object
    rc2_joystick: object


def resolve_engine_root(engine_root=None):
    """Locate the external dji-rc2-linux-joystick repository without modifying it."""
    raw = engine_root or os.environ.get("RC2_ENGINE_ROOT") or DEFAULT_ENGINE_ROOT
    root = Path(raw).expanduser().resolve()
    required = ("duml.py", "rc2link.py", "rc2_joystick.py")
    missing = [name for name in required if not (root / name).is_file()]
    if missing:
        raise FileNotFoundError(
            f"Upstream engine not found at {root} (missing: {', '.join(missing)}). "
            "Pass --engine-root PATH or set RC2_ENGINE_ROOT."
        )
    return root


def load_engine(engine_root=None):
    """Import duml, rc2link, and rc2_joystick from the external upstream repository."""
    root = resolve_engine_root(engine_root)
    root_str = str(root)

    # Reload engine modules if switching between different engine roots in-process.
    for mod_name in _ENGINE_MODULES:
        mod = sys.modules.get(mod_name)
        mod_file = getattr(mod, "__file__", None)
        if mod is not None and mod_file and Path(mod_file).resolve().parent != root:
            sys.modules.pop(mod_name, None)

    if root_str in sys.path:
        sys.path.remove(root_str)
    sys.path.insert(0, root_str)

    duml = importlib.import_module("duml")
    rc2link = importlib.import_module("rc2link")
    rc2_joystick = importlib.import_module("rc2_joystick")
    return UpstreamEngine(root=root, duml=duml, rc2link=rc2link, rc2_joystick=rc2_joystick)


def open_rc2(engine):
    """Open the RC 2, resetting libusb's cached context if rootless toolbox missed hotplug."""
    try:
        return engine.rc2link.RC2()
    except engine.rc2link.NotFound:
        try:
            backend = usb.backend.libusb1._lib_object
            if backend is not None:
                backend.finalize()
                usb.backend.libusb1._lib_object = None
        except Exception:
            pass
        return engine.rc2link.RC2()
