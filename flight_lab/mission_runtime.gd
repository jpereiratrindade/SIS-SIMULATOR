extends Node
## Objective-driven mission runtime (target search, photo framing/occlusion validation G03,
## calibrated medals, and G02 timeout preservation) separate from legacy checkpoint rings.

const CATALOG_PATH := "res://catalog/experiences.json"

var active: bool = false
var started: bool = false
var finished: bool = false
var timed_out: bool = false
var experience_id: String = ""
var experience_revision: int = 1
var score: int = 0
var max_score: int = 1000
var time_limit_s: float = 180.0
var time_left_s: float = 180.0
var elapsed_s: float = 0.0
var medal: String = ""
var objectives: Array[Dictionary] = []
var completed_ids: Dictionary = {}
var photos_valid: int = 0

var _exp_catalog: Dictionary = {}
var _catalog_loaded: bool = false
var _last_countdown_sec: int = -1

func _load_catalog() -> void:
	if _catalog_loaded:
		return
	_catalog_loaded = true
	_exp_catalog = {}
	if not FileAccess.file_exists(CATALOG_PATH):
		return
	var raw_text: String = FileAccess.get_file_as_string(CATALOG_PATH)
	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		return
	var doc: Dictionary = parsed
	var raw_exps: Variant = doc.get("experiences", [])
	if not (raw_exps is Array):
		return
	for item in raw_exps:
		if item is Dictionary:
			var eid: String = str(item.get("experience_id", "")).strip_edges()
			if not eid.is_empty():
				_exp_catalog[eid] = item

func configure_for_experience(exp_id: String, op_mode: String, limit_s: float) -> bool:
	_load_catalog()
	var key: String = exp_id.strip_edges()
	var exp_def: Dictionary = _exp_catalog.get(key, {}) if _exp_catalog.has(key) else {}
	var raw_objs: Variant = exp_def.get("objectives", [])
	var parsed_objs: Array[Dictionary] = []
	var has_target_obj := false
	if raw_objs is Array:
		for item in raw_objs:
			if item is Dictionary:
				var o_type: String = str(item.get("type", ""))
				if o_type in ["locate_target", "capture_target_photo", "land_home"]:
					parsed_objs.append(item.duplicate(true))
				if o_type in ["locate_target", "capture_target_photo"]:
					has_target_obj = true
	if not has_target_obj or op_mode != "game":
		set_inactive()
		return false

	experience_id = key
	experience_revision = int(exp_def.get("revision", 1))
	objectives = parsed_objs
	max_score = 0
	for obj in objectives:
		max_score += int(obj.get("points", 0))
	if max_score <= 0:
		max_score = 1000
	time_limit_s = limit_s if limit_s > 0.0 else float(exp_def.get("duration_s", 180.0))
	reset_run()
	active = true
	return true

func set_inactive() -> void:
	active = false
	started = false
	finished = false
	timed_out = false
	experience_id = ""
	objectives = []
	completed_ids.clear()
	score = 0
	medal = ""
	photos_valid = 0
	_last_countdown_sec = -1

func reset_run() -> void:
	time_left_s = time_limit_s
	elapsed_s = 0.0
	started = false
	finished = false
	timed_out = false
	score = 0
	medal = ""
	completed_ids.clear()
	photos_valid = 0
	_last_countdown_sec = -1

func _compute_medal() -> String:
	var ratio: float = float(score) / float(maxi(1, max_score))
	if ratio >= 0.90:
		return "OURO"
	if ratio >= 0.65:
		return "PRATA"
	if ratio >= 0.35:
		return "BRONZE"
	return "CONCLUÍDO"

func _find_target(target_id: String, world_targets: Array[Dictionary]) -> Dictionary:
	for t in world_targets:
		if str(t.get("id", "")) == target_id:
			return t
	return {}

func _point_inside_obstacle(p: Vector3, obs: Dictionary) -> bool:
	var o_type: String = str(obs.get("type", "cylinder"))
	var c: Vector3 = obs.get("center", Vector3.ZERO)
	if o_type == "cylinder":
		var rad: float = float(obs.get("radius", 0.5))
		var h: float = float(obs.get("height", 2.0))
		return p.y >= c.y and p.y <= (c.y + h) and Vector2(p.x - c.x, p.z - c.z).length() <= rad
	var he: Vector3 = obs.get("half_extents", Vector3(0.5, 0.5, 0.5))
	var d: Vector3 = p - c
	return absf(d.x) <= he.x and absf(d.y) <= he.y and absf(d.z) <= he.z

func _is_occluded(from_pos: Vector3, to_pos: Vector3, obstacles: Array[Dictionary]) -> bool:
	var dist: float = from_pos.distance_to(to_pos)
	if dist < 1.0 or obstacles.is_empty():
		return false
	var samples: int = clampi(int(ceil(dist / 1.5)), 8, 40)
	for i in range(1, samples):
		var t: float = float(i) / float(samples)
		var pt: Vector3 = from_pos.lerp(to_pos, t)
		for obs in obstacles:
			if _point_inside_obstacle(pt, obs):
				return true
	return false

func evaluate_target_in_camera(cam: Camera3D, drone_pos: Vector3, target: Dictionary, obstacles: Array[Dictionary], min_dist: float = 3.0, max_dist: float = 65.0) -> Dictionary:
	if target.is_empty() or not is_instance_valid(cam):
		return {"ok": false, "reason": "missing_target"}
	var tgt_pos: Vector3 = target.get("pos", Vector3.ZERO)
	var dist: float = cam.position.distance_to(tgt_pos)
	if dist < min_dist or dist > max_dist:
		return {"ok": false, "reason": "out_of_range", "dist": dist}

	# Mathematically exact camera projection (consistent in both GPU and headless modes)
	var cam_xform := Transform3D(Basis.from_euler(cam.rotation), cam.position)
	var local_p: Vector3 = cam_xform.affine_inverse() * tgt_pos
	if local_p.z >= -0.5:
		return {"ok": false, "reason": "behind_camera"}
	var half_v: float = tan(deg_to_rad(clampf(cam.fov, 10.0, 120.0) * 0.5))
	var half_h: float = half_v * (1280.0 / 720.0)
	var nx: float = local_p.x / (-local_p.z * half_h)
	var ny: float = local_p.y / (-local_p.z * half_v)
	if absf(nx) > 0.85 or absf(ny) > 0.85:
		return {"ok": false, "reason": "out_of_frame", "nx": nx, "ny": ny}

	if _is_occluded(cam.position, tgt_pos, obstacles):
		return {"ok": false, "reason": "occluded"}
	return {"ok": true, "dist": dist, "nx": nx, "ny": ny}

func _all_photo_locate_done() -> bool:
	for obj in objectives:
		var oid: String = str(obj.get("id", ""))
		var otype: String = str(obj.get("type", ""))
		if otype in ["locate_target", "capture_target_photo"] and not completed_ids.has(oid):
			return false
	return true

func step(dt: float, _drone_pos: Vector3, airborne: bool, cam: Camera3D, world_targets: Array[Dictionary], obstacles: Array[Dictionary]) -> Dictionary:
	if not active or finished:
		return {}
	var just_started := false
	if airborne and not started:
		started = true
		just_started = true
	var tick_sec := -1
	if started:
		elapsed_s += dt
		if time_limit_s > 0.0:
			time_left_s = maxf(0.0, time_left_s - dt)
			if time_left_s > 0.0 and time_left_s <= 10.0:
				var sec_now := int(ceilf(time_left_s))
				if sec_now != _last_countdown_sec:
					_last_countdown_sec = sec_now
					tick_sec = sec_now
			if time_left_s <= 0.0:
				finished = true
				timed_out = true
				medal = _compute_medal()
				return {"event": "TIMEOUT"}

	for obj in objectives:
		var oid: String = str(obj.get("id", ""))
		if completed_ids.has(oid):
			continue
		if str(obj.get("type", "")) == "locate_target":
			var tid: String = str(obj.get("target_id", ""))
			var tgt: Dictionary = _find_target(tid, world_targets)
			var res: Dictionary = evaluate_target_in_camera(cam, cam.position, tgt, obstacles, 3.0, 65.0)
			if bool(res.get("ok", false)):
				completed_ids[oid] = true
				var pts: int = int(obj.get("points", 300))
				score += pts
				return {
					"event": "OBJECTIVE",
					"id": oid,
					"target_id": tid,
					"points": pts,
					"all_done": _all_photo_locate_done(),
				}
	if just_started:
		return {"event": "START"}
	if tick_sec > 0:
		return {"event": "TICK", "sec": tick_sec}
	return {}

func on_photo(drone_pos: Vector3, cam: Camera3D, world_targets: Array[Dictionary], obstacles: Array[Dictionary]) -> Dictionary:
	if not active or finished:
		return {"awarded": 0, "reason": "inactive"}
	var last_reason: String = "no_pending_target"
	for obj in objectives:
		var oid: String = str(obj.get("id", ""))
		if completed_ids.has(oid):
			continue
		var otype: String = str(obj.get("type", ""))
		if otype == "capture_target_photo":
			var tid: String = str(obj.get("target_id", ""))
			var tgt: Dictionary = _find_target(tid, world_targets)
			var max_r: float = 80.0 if str(tgt.get("type", "")) == "plot" else 55.0
			var res: Dictionary = evaluate_target_in_camera(cam, drone_pos, tgt, obstacles, 3.0, max_r)
			if bool(res.get("ok", false)):
				# Also auto-complete matching locate_target if pending
				for lobj in objectives:
					if str(lobj.get("type", "")) == "locate_target" and str(lobj.get("target_id", "")) == tid:
						var loid: String = str(lobj.get("id", ""))
						if not completed_ids.has(loid):
							completed_ids[loid] = true
							score += int(lobj.get("points", 0))
				completed_ids[oid] = true
				photos_valid += 1
				var pts: int = int(obj.get("points", 400))
				score += pts
				return {
					"event": "OBJECTIVE",
					"awarded": pts,
					"id": oid,
					"target_id": tid,
					"all_done": _all_photo_locate_done(),
				}
			last_reason = str(res.get("reason", "not_framed"))
	return {"awarded": 0, "reason": last_reason}

func on_landing(dist_home: float, _touch_speed: float) -> String:
	if not active or finished or not _all_photo_locate_done():
		return ""
	if dist_home > 3.2:
		return ""
	for obj in objectives:
		if str(obj.get("type", "")) == "land_home":
			var oid: String = str(obj.get("id", ""))
			if not completed_ids.has(oid):
				completed_ids[oid] = true
				score += int(obj.get("points", 300))
	finished = true
	medal = _compute_medal()
	return "MISSÃO CONCLUÍDA • MEDALHA %s • %d PTS" % [medal, score]

func get_snapshot() -> Dictionary:
	return {
		"active": active,
		"started": started,
		"finished": finished,
		"timed_out": timed_out,
		"experience_id": experience_id,
		"experience_revision": experience_revision,
		"score": score,
		"max_score": max_score,
		"time_limit_s": time_limit_s,
		"time_left_s": time_left_s,
		"elapsed_s": elapsed_s,
		"photos_valid": photos_valid,
		"done_count": completed_ids.size(),
		"total_count": objectives.size(),
		"all_targets_done": _all_photo_locate_done(),
		"medal": medal,
	}
