extends Node3D
## 3D checkpoint circuit, arcade state machine, and scoring for Flight Lab Game Mode.

const GameAvatars = preload("res://game_avatars.gd")
const GameHall = preload("res://game_hall.gd")

const CHECKPOINTS := [
	{"pos": Vector3(0.0, 5.0, -12.0), "rot_y": 0.0},
	{"pos": Vector3(-7.0, 7.5, -24.0), "rot_y": 25.0},
	{"pos": Vector3(9.5, 13.0, -28.0), "rot_y": -65.0},
	{"pos": Vector3(0.0, 9.5, -44.0), "rot_y": 15.0},
	{"pos": Vector3(-4.0, 5.5, -18.0), "rot_y": -20.0},
]
const TRIGGER_RADIUS := 2.7
const POPUP_TTL := 1.8

var active: bool = false
var phase: String = "INACTIVE" # INACTIVE, LOBBY, PLAYING, RESULTS
var started: bool = false
var finished: bool = false
var score: int = 0
var time_limit_s: float = 120.0
var time_left_s: float = 120.0
var elapsed_s: float = 0.0
var next_cp: int = 0
var photos_awarded: int = 0
var medal: String = ""
var outcome: String = ""

var avatar_id: String = "falcon"
var player_name: String = "FALCON"
var wind_profile: String = "ALEATORIO"
var gust_mode: int = 3
var streak: int = 0
var max_streak: int = 0
var cp_pts: int = 0
var streak_bonus_pts: int = 0
var photo_pts: int = 0
var landing_bonus_pts: int = 0
var time_bonus_pts: int = 0
var collision_penalty_pts: int = 0
var collisions_in_run: int = 0

var popups: Array[Dictionary] = []
var last_record_result: Dictionary = {}
var hall: GameHall = GameHall.new()

var _pivots: Array[Node3D] = []
var _meshes: Array[MeshInstance3D] = []
var _home_beacon: MeshInstance3D
var _mat_next: StandardMaterial3D
var _mat_pending: StandardMaterial3D
var _mat_done: StandardMaterial3D
var _mat_beacon: StandardMaterial3D
var _anim_t: float = 0.0
var _last_countdown_sec: int = -1

func _ready() -> void:
	visible = false
	hall.load_all()
	var prof := hall.get_profile()
	avatar_id = str(prof.get("avatar_id", "falcon"))
	player_name = str(prof.get("player_name", "FALCON"))
	time_limit_s = clampf(float(prof.get("time_limit_s", 120.0)), 60.0, 300.0)
	wind_profile = str(prof.get("wind_profile", "ALEATORIO"))
	gust_mode = clampi(int(prof.get("gust_mode", 3)), 0, 3)
	time_left_s = time_limit_s

	_mat_next = _make_mat(Color("ffc777"))
	_mat_pending = _make_mat(Color("38bdf8"))
	_mat_done = _make_mat(Color("22c55e"))
	_mat_beacon = _make_mat(Color("fbbf24"))

	for cp in CHECKPOINTS:
		var pivot := Node3D.new()
		pivot.position = cp["pos"]
		pivot.rotation_degrees.y = float(cp["rot_y"])
		add_child(pivot)
		_pivots.append(pivot)

		var torus := TorusMesh.new()
		torus.inner_radius = 2.05
		torus.outer_radius = 2.4
		torus.rings = 24
		torus.ring_segments = 12
		var mi := MeshInstance3D.new()
		mi.mesh = torus
		mi.rotation_degrees.x = 90.0
		mi.material_override = _mat_pending
		pivot.add_child(mi)
		_meshes.append(mi)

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

	_refresh_materials()

func _make_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 1.5
	m.roughness = 0.25
	return m

func _refresh_materials() -> void:
	for i in range(_meshes.size()):
		if i < next_cp:
			_meshes[i].material_override = _mat_done
		elif i == next_cp:
			_meshes[i].material_override = _mat_next
		else:
			_meshes[i].material_override = _mat_pending

func _compute_medal() -> String:
	if score >= 1000:
		return "OURO"
	if score >= 700:
		return "PRATA"
	if score >= 400:
		return "BRONZE"
	return "CONCLUÍDO"

func _push_popup(text: String, color: Color) -> void:
	popups.append({"text": text, "color": color, "age": 0.0})
	if popups.size() > 6:
		popups.remove_at(0)

func _finalize_hall_entry() -> void:
	last_record_result = hall.record_run({
		"player_name": player_name,
		"avatar_id": avatar_id,
		"score": score,
		"medal": medal,
		"checkpoints": next_cp,
		"total_cp": CHECKPOINTS.size(),
		"photos": photos_awarded,
		"collisions": collisions_in_run,
		"elapsed_s": snappedf(elapsed_s, 0.1),
		"time_left_s": snappedf(time_left_s, 0.1),
		"outcome": outcome,
	})

func set_active(enabled: bool, limit_s: float = -1.0) -> void:
	active = enabled
	visible = enabled
	if enabled:
		var target_limit := limit_s if limit_s > 0.0 else time_limit_s
		reset_run(target_limit)
		phase = "LOBBY"
	else:
		phase = "INACTIVE"
		started = false
		finished = false
		score = 0
		next_cp = 0
		photos_awarded = 0
		medal = ""
		outcome = ""
		streak = 0
		max_streak = 0
		popups.clear()
		last_record_result = {}
		if _home_beacon != null:
			_home_beacon.visible = false
		_refresh_materials()

func reset_run(limit_s: float = -1.0) -> void:
	if limit_s > 0.0:
		time_limit_s = clampf(limit_s, 60.0, 300.0)
	time_left_s = time_limit_s
	elapsed_s = 0.0
	started = false
	finished = false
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
	_anim_t = 0.0
	_last_countdown_sec = -1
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
		set_active(true, time_limit_s)
	else:
		phase = "LOBBY"

func start_run(limit_s: float = -1.0) -> void:
	if not active:
		active = true
		visible = true
	reset_run(limit_s)
	phase = "PLAYING"
	hall.set_profile_selection(avatar_id, player_name, time_limit_s)
	_push_popup("DECOLE E PASSE PELOS 5 ANÉIS!", Color("59d9ef"))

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

func apply_academy_student(student_alias: String) -> void:
	var trimmed := student_alias.strip_edges()
	if not trimmed.is_empty():
		set_player_name(trimmed)

func reset_hall() -> void:
	hall.reset_hall()

func step(dt: float, drone_pos: Vector3, airborne: bool) -> Dictionary:
	if not active:
		return {}
	_anim_t += dt

	# Age and prune floating arcade popups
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
		var show_beacon := active and next_cp >= CHECKPOINTS.size() and not finished
		_home_beacon.visible = show_beacon
		if show_beacon:
			var bs := 1.0 + 0.12 * sin(_anim_t * 6.0)
			_home_beacon.scale = Vector3(bs, 1.0, bs)

	if finished:
		return {}

	# Preserve backward compatibility if airborne step occurs directly after set_active()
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
		time_left_s = maxf(0.0, time_left_s - dt)
		if time_left_s > 0.0 and time_left_s <= 10.0:
			var sec_now := int(ceilf(time_left_s))
			if sec_now != _last_countdown_sec:
				_last_countdown_sec = sec_now
				tick_sec = sec_now
		if time_left_s <= 0.0:
			finished = true
			phase = "RESULTS"
			outcome = "TIMEOUT"
			medal = _compute_medal()
			_finalize_hall_entry()
			return {
				"event": "TIMEOUT",
				"is_new_record": bool(last_record_result.get("is_new_record", false)),
				"rank": int(last_record_result.get("rank", 0)),
			}

	if next_cp < CHECKPOINTS.size():
		var target_pos: Vector3 = CHECKPOINTS[next_cp]["pos"]
		if drone_pos.distance_to(target_pos) <= TRIGGER_RADIUS:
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
				_push_popup("+%d CHECKPOINT %d/%d!" % [gained, next_cp, CHECKPOINTS.size()], Color("70e0aa"))
			return {
				"event": "CHECKPOINT",
				"cp": next_cp,
				"total": CHECKPOINTS.size(),
				"all_done": next_cp >= CHECKPOINTS.size(),
				"points": gained,
				"streak": streak,
				"just_started": just_started,
			}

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
	if not active or finished or next_cp < CHECKPOINTS.size():
		return ""
	finished = true
	phase = "RESULTS"
	outcome = "VICTORY"
	var landing_bonus := 250 if (dist_home <= 1.8 and touch_speed <= 2.2) else 100
	var time_bonus := maxi(0, int(time_left_s) * 2)
	landing_bonus_pts = landing_bonus
	time_bonus_pts = time_bonus
	score += landing_bonus + time_bonus
	medal = _compute_medal()
	_finalize_hall_entry()
	return "GAME FINALIZADO • MEDALHA %s • %d PTS (Pouso +%d, Tempo +%d)" % [medal, score, landing_bonus, time_bonus]

func get_active_target_world_pos(home_pos: Vector3) -> Vector3:
	if next_cp < CHECKPOINTS.size():
		return CHECKPOINTS[next_cp]["pos"]
	return home_pos + Vector3(0.0, 1.2, 0.0)

func get_snapshot(drone_pos: Vector3, home_pos: Vector3) -> Dictionary:
	var dist := 0.0
	var rel := Vector2.ZERO
	var target_world := get_active_target_world_pos(home_pos)
	if active and next_cp < CHECKPOINTS.size():
		var cp_pos: Vector3 = CHECKPOINTS[next_cp]["pos"]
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
		"score": score,
		"time_limit_s": time_limit_s,
		"time_left_s": time_left_s,
		"elapsed_s": elapsed_s,
		"next_cp": next_cp,
		"total_cp": CHECKPOINTS.size(),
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
		"profile": hall.get_profile().duplicate(true),
	}
