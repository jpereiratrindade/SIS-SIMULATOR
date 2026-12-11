extends Node3D
## 3D parameterized checkpoint circuit, arcade state machine, and scoring for Flight Lab Game/Course modes.

const GameAvatars = preload("res://game_avatars.gd")
const GameHall = preload("res://game_hall.gd")

const CATALOG_PATH := "res://catalog/experiences.json"
const DEFAULT_CHECKPOINTS := [
	{"pos": Vector3(0.0, 5.0, -12.0), "rot_y": 0.0, "radius": 2.35},
	{"pos": Vector3(-7.0, 7.5, -24.0), "rot_y": 25.0, "radius": 2.35},
	{"pos": Vector3(9.5, 13.0, -28.0), "rot_y": -65.0, "radius": 2.35},
	{"pos": Vector3(0.0, 9.5, -44.0), "rot_y": 15.0, "radius": 2.35},
	{"pos": Vector3(-4.0, 5.5, -18.0), "rot_y": -20.0, "radius": 2.35},
]
const CHECKPOINTS := DEFAULT_CHECKPOINTS
const POPUP_TTL := 1.8

var active: bool = false
var phase: String = "INACTIVE" # INACTIVE, LOBBY, PLAYING, RESULTS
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
var outcome: String = ""
var experience_id: String = ""
var checkpoints: Array[Dictionary] = []

var avatar_id: String = "falcon"
var player_name: String = "FALCON"
var wind_profile: String = "ALEATORIO"
var gust_mode: int = 3
var selected_world_id: String = "LEGACY"
var streak: int = 0
var max_streak: int = 0
var cp_pts: int = 0
var streak_bonus_pts: int = 0
var photo_pts: int = 0
var landing_bonus_pts: int = 0
var time_bonus_pts: int = 0
var collision_penalty_pts: int = 0
var collisions_in_run: int = 0
var last_run_kind: String = "checkpoints"
var last_run_total_cp: int = 5
var last_run_world_id: String = "LEGACY"

var popups: Array[Dictionary] = []
var last_record_result: Dictionary = {}
var hall: GameHall = GameHall.new()

var _exp_catalog: Dictionary = {}
var _catalog_loaded: bool = false
var _pivots: Array[Node3D] = []
var _meshes: Array[MeshInstance3D] = []
var _labels: Array[Label3D] = []
var _home_beacon: MeshInstance3D
var _mat_next: StandardMaterial3D
var _mat_pending: StandardMaterial3D
var _mat_done: StandardMaterial3D
var _mat_beacon: StandardMaterial3D
var _anim_t: float = 0.0
var _last_countdown_sec: int = -1
var _prev_pos: Vector3 = Vector3.ZERO
var _has_prev_pos: bool = false

func _ready() -> void:
	visible = false
	hall.load_all()
	var prof := hall.get_profile()
	avatar_id = str(prof.get("avatar_id", "falcon"))
	player_name = str(prof.get("player_name", "FALCON"))
	time_limit_s = clampf(float(prof.get("time_limit_s", 120.0)), 60.0, 300.0)
	wind_profile = str(prof.get("wind_profile", "ALEATORIO"))
	gust_mode = clampi(int(prof.get("gust_mode", 3)), 0, 3)
	selected_world_id = str(prof.get("world_id", "LEGACY"))
	time_left_s = time_limit_s

	_mat_next = _make_mat(Color("ffc777"))
	_mat_pending = _make_mat(Color("38bdf8"))
	_mat_done = _make_mat(Color("22c55e"))
	_mat_beacon = _make_mat(Color("fbbf24"))

	var b_torus := TorusMesh.new()
	b_torus.inner_radius = 1.45
	b_torus.outer_radius = 1.72
	b_torus.rings = 24
	b_torus.ring_segments = 12
	_home_beacon = MeshInstance3D.new()
	_home_beacon.mesh = b_torus
	_home_beacon.position = Vector3(0.0, 0.35, 0.0)
	_home_beacon.material_override = _mat_beacon
	_home_beacon.visible = false
	add_child(_home_beacon)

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

func _push_popup(text: String, color: Color) -> void:
	popups.append({"text": text, "color": color, "age": 0.0})
	if popups.size() > 6:
		popups.remove_at(0)

func _finalize_hall_entry() -> void:
	if unlimited_time:
		return
	last_record_result = hall.record_run({
		"player_name": player_name,
		"avatar_id": avatar_id,
		"world_id": selected_world_id,
		"score": score,
		"medal": medal,
		"checkpoints": next_cp,
		"total_cp": checkpoints.size(),
		"photos": photos_awarded,
		"collisions": collisions_in_run,
		"elapsed_s": snappedf(elapsed_s, 0.1),
		"time_left_s": snappedf(time_left_s, 0.1),
		"outcome": outcome,
	})

func record_external_mission(mission_snap: Dictionary, outcome_str: String, world_id_str: String) -> Dictionary:
	score = int(mission_snap.get("score", 0))
	medal = str(mission_snap.get("medal", "CONCLUÍDO"))
	if medal.is_empty():
		medal = "CONCLUÍDO"
	outcome = outcome_str
	finished = true
	timed_out = (outcome_str == "TIMEOUT")
	phase = "RESULTS"
	next_cp = int(mission_snap.get("done_count", 0))
	elapsed_s = float(mission_snap.get("elapsed_s", 0.0))
	time_left_s = float(mission_snap.get("time_left_s", 0.0))
	photos_awarded = photo_count_for_mission(mission_snap)
	last_run_kind = "mission"
	last_run_world_id = world_id_str
	last_run_total_cp = maxi(1, int(mission_snap.get("total_count", 3)))
	cp_pts = score
	streak_bonus_pts = 0
	photo_pts = 0
	landing_bonus_pts = 0
	time_bonus_pts = 0
	collision_penalty_pts = 0
	last_record_result = hall.record_run({
		"player_name": player_name,
		"avatar_id": avatar_id,
		"world_id": world_id_str,
		"score": score,
		"medal": medal,
		"checkpoints": int(mission_snap.get("done_count", 0)),
		"total_cp": last_run_total_cp,
		"photos": photos_awarded,
		"collisions": collisions_in_run,
		"elapsed_s": snappedf(elapsed_s, 0.1),
		"time_left_s": snappedf(time_left_s, 0.1),
		"outcome": outcome,
	})
	return last_record_result

func photo_count_for_mission(mission_snap: Dictionary) -> int:
	if mission_snap.has("photos_valid"):
		return int(mission_snap.get("photos_valid", 0))
	return int(mission_snap.get("done_count", 0))

func configure_for_experience(exp_id: String, op_mode: String, limit_s: float) -> bool:
	_load_catalog()
	var key: String = exp_id.strip_edges()
	var exp_def: Dictionary = get_experience_def(key)
	var exp_world := str(exp_def.get("world_id", "")).strip_edges()
	if not exp_world.is_empty():
		selected_world_id = exp_world
	var raw_cps: Variant = exp_def.get("checkpoints", [])
	if raw_cps is Array and not raw_cps.is_empty():
		experience_id = key
		_set_checkpoints_from_raw(raw_cps)
		set_active(true, limit_s)
		phase = "PLAYING"
		return true
	experience_id = key
	if op_mode == "game":
		_set_checkpoints_from_raw(DEFAULT_CHECKPOINTS)
		set_active(true, limit_s if limit_s > 0.0 else 120.0)
		phase = "PLAYING"
		return true
	set_active(false, 120.0)
	return false

func set_active(enabled: bool, limit_s: float = -1.0) -> void:
	active = enabled
	visible = enabled
	if enabled:
		if checkpoints.is_empty():
			_set_checkpoints_from_raw(DEFAULT_CHECKPOINTS)
		reset_run(limit_s)
		phase = "LOBBY"
	else:
		phase = "INACTIVE"
		started = false
		finished = false
		timed_out = false
		unlimited_time = false
		elapsed_s = 0.0
		score = 0
		next_cp = 0
		photos_awarded = 0
		medal = ""
		outcome = ""
		streak = 0
		max_streak = 0
		popups.clear()
		last_record_result = {}
		_has_prev_pos = false
		if _home_beacon != null:
			_home_beacon.visible = false
		_refresh_materials()

func reset_run(limit_s: float = -1.0) -> void:
	if limit_s >= 0.0:
		unlimited_time = limit_s <= 0.0
		time_limit_s = 0.0 if unlimited_time else clampf(limit_s, 30.0, 600.0)
	time_left_s = time_limit_s
	elapsed_s = 0.0
	started = false
	finished = false
	timed_out = false
	score = 0
	next_cp = 0
	photos_awarded = 0
	medal = ""
	outcome = ""
	streak = 0
	max_streak = 0
	cp_pts = 0
	streak_bonus_pts = 0
	photo_pts = 0
	landing_bonus_pts = 0
	time_bonus_pts = 0
	collision_penalty_pts = 0
	collisions_in_run = 0
	last_run_kind = "checkpoints"
	last_run_total_cp = maxi(1, checkpoints.size())
	last_run_world_id = selected_world_id
	_anim_t = 0.0
	_last_countdown_sec = -1
	_prev_pos = Vector3.ZERO
	_has_prev_pos = false
	popups.clear()
	last_record_result = {}
	for i in range(_pivots.size()):
		_pivots[i].scale = Vector3.ONE
		if i < _meshes.size():
			_meshes[i].rotation.y = 0.0
	if _home_beacon != null:
		_home_beacon.visible = false
		_home_beacon.scale = Vector3.ONE
	_refresh_materials()

func open_lobby() -> void:
	if not active:
		set_active(true, time_limit_s if time_limit_s > 0.0 else 120.0)
	else:
		phase = "LOBBY"

func start_run(limit_s: float = -1.0) -> void:
	if not active:
		active = true
		visible = true
	if checkpoints.is_empty():
		_set_checkpoints_from_raw(DEFAULT_CHECKPOINTS)
	var use_limit := limit_s if limit_s > 0.0 else (time_limit_s if time_limit_s > 0.0 else 120.0)
	reset_run(use_limit)
	phase = "PLAYING"
	hall.set_profile_selection(avatar_id, player_name, time_limit_s)
	_push_popup("DECOLE E PASSE PELOS %d ANÉIS!" % checkpoints.size(), Color("59d9ef"))

func select_avatar(new_id: String) -> Dictionary:
	var av := GameAvatars.get_by_id(new_id)
	var old_default := str(GameAvatars.get_by_id(avatar_id)["name"])
	avatar_id = str(av["id"])
	if player_name.is_empty() or player_name == old_default:
		player_name = str(av["name"])
	hall.set_profile_selection(avatar_id, player_name, time_limit_s)
	return av

func set_player_name(raw_name: String) -> String:
	var fallback := str(GameAvatars.get_by_id(avatar_id)["name"])
	player_name = hall.sanitize_name(raw_name, fallback)
	hall.set_profile_selection(avatar_id, player_name, time_limit_s)
	return player_name

func set_time_limit(limit_s: float) -> void:
	time_limit_s = clampf(limit_s, 60.0, 300.0)
	unlimited_time = false
	if not started and not finished:
		time_left_s = time_limit_s
	hall.set_profile_selection(avatar_id, player_name, time_limit_s)

func set_wind_config(new_profile: String, new_gust_mode: int) -> void:
	var wp := new_profile.strip_edges().to_upper()
	if not (wp in ["CALMO", "BRISA", "MODERADO", "FORTE", "ALEATORIO"]):
		wp = "ALEATORIO"
	wind_profile = wp
	gust_mode = clampi(new_gust_mode, 0, 3)
	hall.set_profile_wind(wind_profile, gust_mode)

func set_world_choice(world_id: String) -> void:
	var wid := world_id.strip_edges().to_upper()
	if not (wid in ["LEGACY", "ARENA", "PAMPA", "FARM"]):
		wid = "LEGACY"
	selected_world_id = wid
	hall.set_profile_world(selected_world_id)

func apply_academy_student(student_alias: String) -> void:
	var trimmed := student_alias.strip_edges()
	if not trimmed.is_empty():
		set_player_name(trimmed)

func reset_hall() -> void:
	hall.reset_hall()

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

	var kept_popups: Array[Dictionary] = []
	for p in popups:
		var age := float(p.get("age", 0.0)) + dt
		if age < POPUP_TTL:
			p["age"] = age
			kept_popups.append(p)
	popups = kept_popups

	for i in range(_pivots.size()):
		if i == next_cp and not finished:
			var s := 1.0 + 0.06 * sin(_anim_t * 5.0)
			_pivots[i].scale = Vector3(s, s, s)
			if i < _meshes.size():
				_meshes[i].rotation.y += dt * 1.4
		else:
			_pivots[i].scale = Vector3.ONE

	if _home_beacon != null:
		var show_beacon := active and next_cp >= checkpoints.size() and not finished
		_home_beacon.visible = show_beacon
		if show_beacon:
			var bs := 1.0 + 0.12 * sin(_anim_t * 6.0)
			_home_beacon.scale = Vector3(bs, 1.0, bs)

	if not _has_prev_pos:
		_prev_pos = drone_pos
		_has_prev_pos = true
		return {}

	if finished:
		_prev_pos = drone_pos
		return {}

	if airborne and phase == "LOBBY":
		phase = "PLAYING"

	var just_started := false
	if airborne and not started:
		started = true
		just_started = true
		_push_popup("VALENDO! GO!", Color("70e0aa"))

	var tick_sec := -1
	if started:
		elapsed_s += dt
		if not unlimited_time:
			time_left_s = maxf(0.0, time_left_s - dt)
			if time_left_s > 0.0 and time_left_s <= 10.0:
				var sec_now := int(ceilf(time_left_s))
				if sec_now != _last_countdown_sec:
					_last_countdown_sec = sec_now
					tick_sec = sec_now
			if time_left_s <= 0.0:
				finished = true
				timed_out = true
				phase = "RESULTS"
				outcome = "TIMEOUT"
				medal = _compute_medal()
				_finalize_hall_entry()
				_refresh_materials()
				_prev_pos = drone_pos
				return {
					"event": "TIMEOUT",
					"is_new_record": bool(last_record_result.get("is_new_record", false)),
					"rank": int(last_record_result.get("rank", 0)),
				}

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
						streak += 1
						max_streak = maxi(max_streak, streak)
						var base_pts := 150
						var bonus := (streak - 1) * 25
						var gained := base_pts + bonus
						cp_pts += base_pts
						streak_bonus_pts += bonus
						score += gained
						_refresh_materials()
						if bonus > 0:
							_push_popup("+%d STREAK x%d!" % [gained, streak], Color("ffc777"))
						else:
							_push_popup("+%d CHECKPOINT %d/%d!" % [gained, next_cp, checkpoints.size()], Color("70e0aa"))
						_prev_pos = drone_pos
						return {
							"event": "CHECKPOINT",
							"cp": next_cp,
							"total": checkpoints.size(),
							"all_done": next_cp >= checkpoints.size(),
							"points": gained,
							"streak": streak,
							"just_started": just_started,
						}

	_prev_pos = drone_pos
	if just_started:
		return {"event": "START"}
	if tick_sec > 0:
		return {"event": "TICK", "sec": tick_sec}
	return {}

func on_photo() -> int:
	if not active or finished or photos_awarded >= 4:
		return 0
	photos_awarded += 1
	photo_pts += 50
	score += 50
	_push_popup("+50 FOTO BÔNUS (%d/4)" % photos_awarded, Color("59d9ef"))
	return 50

func on_collision() -> int:
	if not active or finished:
		return 0
	streak = 0
	collisions_in_run += 1
	collision_penalty_pts += 150
	score = maxi(0, score - 150)
	_push_popup("-150 COLISÃO! (STREAK ZERADO)", Color("ff8181"))
	return -150

func on_landing(dist_home: float, touch_speed: float) -> String:
	if not active or finished or next_cp < checkpoints.size():
		return ""
	finished = true
	phase = "RESULTS"
	outcome = "VICTORY"
	var landing_bonus := 250 if (dist_home <= 1.8 and touch_speed <= 2.2) else 100
	var time_bonus := 0 if unlimited_time else maxi(0, int(time_left_s) * 2)
	landing_bonus_pts = landing_bonus
	time_bonus_pts = time_bonus
	score += landing_bonus + time_bonus
	medal = _compute_medal()
	_finalize_hall_entry()
	_refresh_materials()
	if unlimited_time:
		return "CIRCUITO CONCLUÍDO • %d PTS (Pouso +%d)" % [score, landing_bonus]
	return "GAME FINALIZADO • MEDALHA %s • %d PTS (Pouso +%d, Tempo +%d)" % [medal, score, landing_bonus, time_bonus]

func get_active_target_world_pos(home_pos: Vector3) -> Vector3:
	if next_cp < checkpoints.size():
		return checkpoints[next_cp]["pos"]
	return home_pos + Vector3(0.0, 1.2, 0.0)

func get_snapshot(drone_pos: Vector3, home_pos: Vector3) -> Dictionary:
	var dist := 0.0
	var rel := Vector2.ZERO
	var target_world := get_active_target_world_pos(home_pos)
	if active and next_cp < checkpoints.size():
		var cp_pos: Vector3 = checkpoints[next_cp]["pos"]
		dist = drone_pos.distance_to(cp_pos)
		rel = Vector2(cp_pos.x - home_pos.x, cp_pos.z - home_pos.z)
	elif active:
		dist = Vector2(drone_pos.x - home_pos.x, drone_pos.z - home_pos.z).length()

	var av := GameAvatars.get_by_id(avatar_id)
	var best := hall.get_best_entry()
	var popup_snap: Array[Dictionary] = []
	for p in popups:
		popup_snap.append(p.duplicate())

	return {
		"active": active,
		"phase": phase,
		"started": started,
		"finished": finished,
		"timed_out": timed_out,
		"unlimited_time": unlimited_time,
		"experience_id": experience_id,
		"score": score,
		"time_limit_s": time_limit_s,
		"time_left_s": time_left_s,
		"elapsed_s": elapsed_s,
		"next_cp": next_cp,
		"total_cp": last_run_total_cp if (finished and last_run_kind == "mission") else checkpoints.size(),
		"last_run_kind": last_run_kind,
		"last_run_world_id": last_run_world_id,
		"medal": medal,
		"outcome": outcome,
		"next_cp_dist": dist,
		"next_cp_rel": rel,
		"target_world_pos": target_world,
		"avatar_id": avatar_id,
		"avatar_name": str(av["name"]),
		"avatar_title": str(av["title"]),
		"avatar_accent": av["accent"],
		"player_name": player_name,
		"streak": streak,
		"max_streak": max_streak,
		"cp_pts": cp_pts,
		"streak_bonus_pts": streak_bonus_pts,
		"photo_pts": photo_pts,
		"landing_bonus_pts": landing_bonus_pts,
		"time_bonus_pts": time_bonus_pts,
		"collision_penalty_pts": collision_penalty_pts,
		"collisions_in_run": collisions_in_run,
		"photos_awarded": photos_awarded,
		"popups": popup_snap,
		"last_record": last_record_result.duplicate(true),
		"hall_entries": hall.get_entries().duplicate(true),
		"hall_revision": hall.revision,
		"best_score": int(best.get("score", 0)),
		"best_player": str(best.get("player_name", "—")),
		"wind_profile": wind_profile,
		"gust_mode": gust_mode,
		"selected_world_id": selected_world_id,
		"profile": hall.get_profile().duplicate(true),
	}
