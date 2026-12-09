"""Single-source loader and strict validator for Flight Lab worlds & experiences catalogs."""
import json
import math
import re
from pathlib import Path

from .missions import SCENARIOS

_DEFAULT_CATALOG_DIR = Path(__file__).resolve().parent.parent / "flight_lab" / "catalog"
_WORLD_ID_RE = re.compile(r"^[A-Z0-9_]{2,32}$")
_EXP_ID_RE = re.compile(r"^[A-Z0-9_-]{3,48}$")
_IMPL_RE = re.compile(r"^res://worlds/[a-z0-9_]+/[a-z0-9_]+\.(gd|tscn)$")
_STATUSES = ("ready", "experimental", "planned")
_MODES = ("demo", "course", "game", "local")


def _check_vec3(vec, label):
    if not isinstance(vec, list) or len(vec) != 3:
        raise ValueError(f"{label} must be a 3-element array.")
    out = []
    for item in vec:
        if isinstance(item, bool) or not isinstance(item, (int, float)) or not math.isfinite(float(item)):
            raise ValueError(f"{label} must contain finite numbers.")
        out.append(float(item))
    return out


def validate_catalog(worlds_doc, experiences_doc):
    """Validate and enrich loaded worlds and experiences dictionaries."""
    if not isinstance(worlds_doc, dict) or worlds_doc.get("schema_version") != "1.0":
        raise ValueError("Invalid worlds catalog schema_version.")
    if not isinstance(experiences_doc, dict) or experiences_doc.get("schema_version") != "1.0":
        raise ValueError("Invalid experiences catalog schema_version.")

    raw_worlds = worlds_doc.get("worlds")
    raw_exps = experiences_doc.get("experiences")
    if not isinstance(raw_worlds, list) or not raw_worlds:
        raise ValueError("Worlds list must be non-empty.")
    if not isinstance(raw_exps, list) or not raw_exps:
        raise ValueError("Experiences list must be non-empty.")

    worlds_out = []
    worlds_by_id = {}
    for w in raw_worlds:
        if not isinstance(w, dict):
            raise ValueError("World entry must be an object.")
        wid = str(w.get("world_id", "")).strip()
        if not _WORLD_ID_RE.match(wid):
            raise ValueError(f"Invalid world_id: {wid!r}")
        if wid in SCENARIOS:
            raise ValueError(f"world_id {wid!r} collides with legacy scenario ID.")
        if wid in worlds_by_id:
            raise ValueError(f"Duplicate world_id: {wid!r}")

        rev = w.get("revision")
        if isinstance(rev, bool) or not isinstance(rev, int) or rev < 1:
            raise ValueError(f"Invalid revision for {wid}")
        title = str(w.get("title", "")).strip()
        if not title:
            raise ValueError(f"Missing title for {wid}")
        impl = str(w.get("implementation", "")).strip()
        if ".." in impl or not _IMPL_RE.match(impl):
            raise ValueError(f"Invalid implementation path for {wid}: {impl!r}")
        if w.get("coordinate_system") != "godot_local_y_up_m":
            raise ValueError(f"Invalid coordinate_system for {wid}")

        bounds = w.get("bounds_m") or {}
        b_min = _check_vec3(bounds.get("min"), f"{wid}.bounds_m.min")
        b_max = _check_vec3(bounds.get("max"), f"{wid}.bounds_m.max")
        for idx in range(3):
            if b_min[idx] >= b_max[idx]:
                raise ValueError(f"{wid}.bounds_m min >= max at axis {idx}")

        home = w.get("home") or {}
        _check_vec3(home.get("position_m"), f"{wid}.home.position_m")
        hdg = home.get("heading_deg")
        if isinstance(hdg, bool) or not isinstance(hdg, (int, float)) or not math.isfinite(float(hdg)):
            raise ValueError(f"Invalid heading_deg for {wid}")

        comp_scenarios = w.get("compatible_scenarios")
        if not isinstance(comp_scenarios, list) or not comp_scenarios:
            raise ValueError(f"{wid} must declare compatible_scenarios")
        for sc in comp_scenarios:
            if sc not in SCENARIOS:
                raise ValueError(f"{wid} references unknown scenario {sc!r}")

        status = w.get("status")
        if status not in _STATUSES:
            raise ValueError(f"Invalid status for {wid}: {status!r}")

        item = dict(w)
        item["playable"] = status in ("ready", "experimental")
        worlds_by_id[wid] = item
        worlds_out.append(item)

    exps_out = []
    exps_by_id = {}
    for e in raw_exps:
        if not isinstance(e, dict):
            raise ValueError("Experience entry must be an object.")
        eid = str(e.get("experience_id", "")).strip()
        if not _EXP_ID_RE.match(eid):
            raise ValueError(f"Invalid experience_id: {eid!r}")
        if eid in exps_by_id:
            raise ValueError(f"Duplicate experience_id: {eid!r}")

        wid = str(e.get("world_id", "")).strip()
        if wid not in worlds_by_id:
            raise ValueError(f"Experience {eid} references unknown world_id {wid!r}")
        world = worlds_by_id[wid]
        if e.get("world_revision") != world["revision"]:
            raise ValueError(f"Experience {eid} world_revision mismatch")

        scen = e.get("scenario")
        if scen not in SCENARIOS or scen not in world["compatible_scenarios"]:
            raise ValueError(f"Experience {eid} uses incompatible scenario {scen!r} for {wid}")

        modes = e.get("allowed_modes")
        if not isinstance(modes, list) or not modes or any(m not in _MODES for m in modes):
            raise ValueError(f"Invalid allowed_modes for {eid}")

        dur = e.get("duration_s")
        if isinstance(dur, bool) or not isinstance(dur, int) or dur < 0:
            raise ValueError(f"Invalid duration_s for {eid}")

        status = e.get("status")
        if status not in _STATUSES:
            raise ValueError(f"Invalid status for {eid}: {status!r}")

        reqs = e.get("requires", [])
        if not isinstance(reqs, list):
            raise ValueError(f"Invalid requires for {eid}")

        env = e.get("environment")
        if env is not None:
            if not isinstance(env, dict):
                raise ValueError(f"Invalid environment for {eid}")
            if "wind_level" in env:
                wl = env["wind_level"]
                if isinstance(wl, bool) or not isinstance(wl, int) or not 0 <= wl <= 3:
                    raise ValueError(f"Invalid wind_level for {eid}")
            if "gnss_enabled" in env and not isinstance(env["gnss_enabled"], bool):
                raise ValueError(f"Invalid gnss_enabled for {eid}")

        cps = e.get("checkpoints")
        if cps is not None:
            if not isinstance(cps, list) or not cps:
                raise ValueError(f"Checkpoints for {eid} must be a non-empty list.")
            wb_min = world["bounds_m"]["min"]
            wb_max = world["bounds_m"]["max"]
            for idx, cp in enumerate(cps):
                if not isinstance(cp, dict):
                    raise ValueError(f"Checkpoint {idx} for {eid} must be an object.")
                pos = _check_vec3(cp.get("pos"), f"{eid}.checkpoints[{idx}].pos")
                if not (wb_min[0] <= pos[0] <= wb_max[0] and wb_min[1] <= pos[1] <= wb_max[1] and wb_min[2] <= pos[2] <= wb_max[2]):
                    raise ValueError(f"Checkpoint {idx} for {eid} outside world bounds.")
                if pos[1] < 1.5:
                    raise ValueError(f"Checkpoint {idx} for {eid} altitude < 1.5 m.")
                rot_y = cp.get("rot_y")
                if isinstance(rot_y, bool) or not isinstance(rot_y, (int, float)) or not math.isfinite(float(rot_y)):
                    raise ValueError(f"Invalid rot_y at checkpoint {idx} for {eid}")
                rad = cp.get("radius")
                if isinstance(rad, bool) or not isinstance(rad, (int, float)) or not math.isfinite(float(rad)) or not 1.2 <= float(rad) <= 5.0:
                    raise ValueError(f"Invalid radius at checkpoint {idx} for {eid}")

        caps = set(world.get("capabilities", []))
        item = dict(e)
        item["world_title"] = world["title"]
        item["playable"] = bool(world["playable"] and status in ("ready", "experimental") and set(reqs).issubset(caps))
        exps_by_id[eid] = item
        exps_out.append(item)

    return {
        "schema_version": "1.0",
        "worlds": worlds_out,
        "experiences": exps_out,
        "worlds_by_id": worlds_by_id,
        "experiences_by_id": exps_by_id,
    }


def load_catalog(catalog_dir=None):
    base = Path(catalog_dir) if catalog_dir is not None else _DEFAULT_CATALOG_DIR
    worlds_doc = json.loads((base / "worlds.json").read_text(encoding="utf-8"))
    experiences_doc = json.loads((base / "experiences.json").read_text(encoding="utf-8"))
    return validate_catalog(worlds_doc, experiences_doc)


def get_world(world_id, catalog_dir=None):
    return load_catalog(catalog_dir)["worlds_by_id"].get(str(world_id or "").strip())


def get_experience(exp_id, catalog_dir=None):
    return load_catalog(catalog_dir)["experiences_by_id"].get(str(exp_id or "").strip())


def is_world_playable(world_id, catalog_dir=None):
    w = get_world(world_id, catalog_dir)
    return bool(w and w["playable"])


def is_experience_playable(exp_id, catalog_dir=None):
    e = get_experience(exp_id, catalog_dir)
    return bool(e and e["playable"])
