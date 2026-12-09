extends Node3D
## 3D parameterized checkpoint circuit and scoring overlay for Flight Lab Game/Course modes.

const CATALOG_PATH := "res://catalog/experiences.json"
const DEFAULT_CHECKPOINTS := [
	{"pos": Vector3(0.0, 5.0, -12.0), "rot_y": 0.0, "radius": 2.35},
	{"pos": Vector3(-7.0, 7.5, -24.0), "rot_y": 25.0, "radius": 2.35},
	{"pos": Vector3(9.5, 13.0, -28.0), "rot_y": -65.0, "radius": 2.35},
	{"pos": Vector3(0.0, 9.5, -44.0), "rot_y": 15.0, "radius": 2.35},
	{"pos": Vector3(-4.0, 5.5, -18.0), "rot_y": -20.0, "radius": 2.35},
]

var active: bool = false
var started: bool = false
var finished: bool = false
var timed_out: bool = false
var unlimited_time: bool = false
var score: int = 0
var time_limit_s: float = 120.0
var time_left_s: float = 120.0
var elapsed_s: float = 0.0
var next_cp: int = 0
var photos_awarded: int = 0
var medal: String = ""
var experience_id: String = ""
var checkpoints: Array[Dictionary] = []

var _exp_catalog: Dictionary = {}
var _catalog_loaded: bool = false
var _pivots: Array[Node3D] = []
var _meshes: Array[MeshInstance3D] = []
var _labels: Array[Label3D] = []
var _mat_next: StandardMaterial3D
var _mat_pending: StandardMaterial3D
var _mat_done: StandardMaterial3D
var _anim_t: float = 0.0
var _prev_pos: Vector3 = Vector3.ZERO
var _has_prev_pos: bool = false

func _ready() -> void:
	visible = false
	_mat_next = _make_mat(Color("ffc777"))
	_mat_pending = _make_mat(Color("38bdf8"))
	_mat_done = _make_mat(Color("22c55e"))
	_load_catalog()
	_set_checkpoints_from_raw(DEFAULT_CHECKPOINTS)

func _make_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 1.5
	m.roughness = 0.25
	return m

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

func get_experience_def(exp_id: String) -> Dictionary:
	_load_catalog()
	var key: String = exp_id.strip_edges()
	if _exp_catalog.has(key):
		var v: Variant = _exp_catalog[key]
		if v is Dictionary:
			return v
	return {}

func _parse_vec3(raw_val: Variant) -> Vector3:
	if raw_val is Vector3:
		return raw_val
	if raw_val is Array and raw_val.size() == 3:
		return Vector3(float(raw_val[0]), float(raw_val[1]), float(raw_val[2]))
	return Vector3.ZERO

func _set_checkpoints_from_raw(raw_list: Array) -> void:
	var parsed: Array[Dictionary] = []
	for item in raw_list:
		if not (item is Dictionary):
			continue
		var d: Dictionary = item
		var cp_pos: Vector3 = _parse_vec3(d.get("pos", Vector3.ZERO))
		var rot_y: float = float(d.get("rot_y", 0.0))
		var rad: float = clampf(float(d.get("radius", 2.35)), 1.2, 5.0)
		parsed.append({"pos": cp_pos, "rot_y": rot_y, "radius": rad})
	if parsed.is_empty():
		for item in DEFAULT_CHECKPOINTS:
			parsed.append({"pos": item["pos"], "rot_y": float(item["rot_y"]), "radius": float(item["radius"])})
	checkpoints = parsed
	_rebuild_rings()

func _rebuild_rings() -> void:
	for p in _pivots:
		if is_instance_valid(p):
			if p.get_parent() == self:
				remove_child(p)
			p.free()
	_pivots.clear()
	_meshes.clear()
	_labels.clear()

	for i in range(checkpoints.size()):
		var cp: Dictionary = checkpoints[i]
		var rad: float = float(cp.get("radius", 2.35))
		var pivot := Node3D.new()
		pivot.position = cp["pos"]
		pivot.rotation_degrees.y = float(cp.get("rot_y", 0.0))
		add_child(pivot)
		_pivots.append(pivot)

		var torus := TorusMesh.new()
		torus.inner_radius = maxf(1.0, rad - 0.30)
		torus.outer_radius = rad + 0.05
		torus.rings = 24
		torus.ring_segments = 12
		var mi := MeshInstance3D.new()
		mi.mesh = torus
		mi.rotation_degrees.x = 90.0
		mi.material_override = _mat_pending
		pivot.add_child(mi)
		_meshes.append(mi)

		var lbl := Label3D.new()
		lbl.position = Vector3(0.0, rad + 0.75, 0.0)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.pixel_size = 0.012
		lbl.font_size = 56
		lbl.outline_size = 10
		lbl.text = "#%d" % (i + 1)
		lbl.modulate = Color("38bdf8")
		pivot.add_child(lbl)
		_labels.append(lbl)

	_refresh_materials()

func _refresh_materials() -> void:
	for i in range(_meshes.size()):
		var done_cp: bool = i < next_cp
		var curr_cp: bool = i == next_cp and not finished
		if done_cp:
			_meshes[i].material_override = _mat_done
			if i < _labels.size():
				_labels[i].text = "✓ #%d" % (i + 1)
				_labels[i].modulate = Color("22c55e")
		elif curr_cp:
			_meshes[i].material_override = _mat_next
			if i < _labels.size():
				_labels[i].text = "▶ #%d" % (i + 1)
				_labels[i].modulate = Color("ffc777")
		else:
			_meshes[i].material_override = _mat_pending
			if i < _labels.size():
				_labels[i].text = "#%d" % (i + 1)
				_labels[i].modulate = Color("38bdf8")

func _compute_medal() -> String:
	var n: int = maxi(1, checkpoints.size())
	var gold: int = n * 200
	var silver: int = n * 140
	var bronze: int = n * 80
	if score >= gold:
		return "OURO"
	if score >= silver:
		return "PRATA"
	if score >= bronze:
		return "BRONZE"
	return "CONCLUÍDO"

func configure_for_experience(exp_id: String, op_mode: String, limit_s: float) -> bool:
	_load_catalog()
	var key: String = exp_id.strip_edges()
	var exp_def: Dictionary = get_experience_def(key)
	var raw_cps: Variant = exp_def.get("checkpoints", [])
	if raw_cps is Array and not raw_cps.is_empty():
		experience_id = key
		_set_checkpoints_from_raw(raw_cps)
		set_active(true, limit_s)
		return true
	experience_id = key
	if op_mode == "game":
		_set_checkpoints_from_raw(DEFAULT_CHECKPOINTS)
		set_active(true, limit_s if limit_s > 0.0 else 120.0)
		return true
	set_active(false, 120.0)
	return false

func set_active(enabled: bool, limit_s: float = 120.0) -> void:
	active = enabled
	visible = enabled
	if enabled:
		if checkpoints.is_empty():
			_set_checkpoints_from_raw(DEFAULT_CHECKPOINTS)
		reset_run(limit_s)
	else:
		started = false
		finished = false
		timed_out = false
		unlimited_time = false
		elapsed_s = 0.0
		score = 0
		next_cp = 0
		photos_awarded = 0
		medal = ""
		_has_prev_pos = false
		_refresh_materials()

func reset_run(limit_s: float = -1.0) -> void:
	if limit_s >= 0.0:
		time_limit_s = limit_s
		unlimited_time = limit_s <= 0.0
	time_left_s = time_limit_s
	elapsed_s = 0.0
	started = false
	finished = false
	timed_out = false
	score = 0
	next_cp = 0
	photos_awarded = 0
	medal = ""
	_anim_t = 0.0
	_prev_pos = Vector3.ZERO
	_has_prev_pos = false
	for p in _pivots:
		p.scale = Vector3.ONE
	_refresh_materials()

func validate_clearance(obstacles: Array[Dictionary], margin: float = 0.4) -> bool:
	for cp in checkpoints:
		var cp_pos: Vector3 = cp["pos"]
		var cp_rad: float = float(cp.get("radius", 2.35)) + margin
		for obs in obstacles:
			var o_type: String = str(obs.get("type", "cylinder"))
			var c: Vector3 = obs.get("center", Vector3.ZERO)
			if o_type == "cylinder":
				var o_rad: float = float(obs.get("radius", 0.5))
				var o_h: float = float(obs.get("height", 2.0))
				var xz_dist: float = Vector2(cp_pos.x - c.x, cp_pos.z - c.z).length()
				if xz_dist <= (cp_rad + o_rad) and cp_pos.y - cp_rad <= (c.y + o_h) and cp_pos.y + cp_rad >= c.y:
					return false
			else:
				var he: Vector3 = obs.get("half_extents", Vector3(0.5, 0.5, 0.5))
				var d: Vector3 = cp_pos - c
				var clamped := Vector3(clampf(d.x, -he.x, he.x), clampf(d.y, -he.y, he.y), clampf(d.z, -he.z, he.z))
				if (d - clamped).length() <= cp_rad:
					return false
	return true

func step(dt: float, drone_pos: Vector3, airborne: bool) -> Dictionary:
	if not active:
		return {}
	_anim_t += dt
	for i in range(_pivots.size()):
		if i == next_cp and not finished:
			var s := 1.0 + 0.06 * sin(_anim_t * 5.0)
			_pivots[i].scale = Vector3(s, s, s)
		else:
			_pivots[i].scale = Vector3.ONE

	if not _has_prev_pos:
		_prev_pos = drone_pos
		_has_prev_pos = true
		return {}

	if finished:
		_prev_pos = drone_pos
		return {}
	if airborne and not started:
		started = true
	if started:
		elapsed_s += dt
		if not unlimited_time:
			time_left_s = maxf(0.0, time_left_s - dt)
			if time_left_s <= 0.0:
				finished = true
				timed_out = true
				medal = _compute_medal()
				_refresh_materials()
				_prev_pos = drone_pos
				return {"event": "TIMEOUT"}

	if next_cp < checkpoints.size():
		var cp: Dictionary = checkpoints[next_cp]
		var target_pos: Vector3 = cp["pos"]
		var ry: float = deg_to_rad(float(cp.get("rot_y", 0.0)))
		var normal: Vector3 = Vector3(sin(ry), 0.0, cos(ry)).normalized()
		var open_radius: float = float(cp.get("radius", 2.35))
		var seg_len: float = _prev_pos.distance_to(drone_pos)
		if seg_len > 0.0001:
			var d0: float = (_prev_pos - target_pos).dot(normal)
			var d1: float = (drone_pos - target_pos).dot(normal)
			if (d0 > 0.0 and d1 <= 0.0) or (d0 < 0.0 and d1 >= 0.0):
				var denom: float = d0 - d1
				if absf(denom) > 0.00001:
					var t: float = clampf(d0 / denom, 0.0, 1.0)
					var hit: Vector3 = _prev_pos.lerp(drone_pos, t)
					if hit.distance_to(target_pos) <= open_radius:
						next_cp += 1
						score += 150
						_refresh_materials()
						_prev_pos = drone_pos
						return {
							"event": "CHECKPOINT",
							"cp": next_cp,
							"total": checkpoints.size(),
							"all_done": next_cp >= checkpoints.size(),
						}
	_prev_pos = drone_pos
	return {}

func on_photo() -> int:
	if not active or finished or photos_awarded >= 4:
		return 0
	photos_awarded += 1
	score += 50
	return 50

func on_collision() -> int:
	if not active or finished:
		return 0
	score = maxi(0, score - 150)
	return -150

func on_landing(dist_home: float, touch_speed: float) -> String:
	if not active or finished or next_cp < checkpoints.size():
		return ""
	finished = true
	var landing_bonus := 250 if (dist_home <= 1.8 and touch_speed <= 2.2) else 100
	var time_bonus := 0 if unlimited_time else maxi(0, int(time_left_s) * 2)
	score += landing_bonus + time_bonus
	medal = _compute_medal()
	_refresh_materials()
	if unlimited_time:
		return "CIRCUITO CONCLUÍDO • %d PTS (Pouso +%d)" % [score, landing_bonus]
	return "GAME FINALIZADO • MEDALHA %s • %d PTS (Pouso +%d, Tempo +%d)" % [medal, score, landing_bonus, time_bonus]

func get_snapshot(drone_pos: Vector3, home_pos: Vector3) -> Dictionary:
	var dist := 0.0
	var rel := Vector2.ZERO
	if active and next_cp < checkpoints.size():
		var cp_pos: Vector3 = checkpoints[next_cp]["pos"]
		dist = drone_pos.distance_to(cp_pos)
		rel = Vector2(cp_pos.x - home_pos.x, cp_pos.z - home_pos.z)
	return {
		"active": active,
		"started": started,
		"finished": finished,
		"timed_out": timed_out,
		"unlimited_time": unlimited_time,
		"elapsed_s": elapsed_s,
		"experience_id": experience_id,
		"score": score,
		"time_left_s": time_left_s,
		"next_cp": next_cp,
		"total_cp": checkpoints.size(),
		"medal": medal,
		"next_cp_dist": dist,
		"next_cp_rel": rel,
	}
