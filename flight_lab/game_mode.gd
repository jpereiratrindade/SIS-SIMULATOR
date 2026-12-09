extends Node3D
## 3D checkpoint circuit and scoring overlay for Flight Lab Game Mode.

const CHECKPOINTS := [
	{"pos": Vector3(0.0, 5.0, -12.0), "rot_y": 0.0},
	{"pos": Vector3(-7.0, 7.5, -24.0), "rot_y": 25.0},
	{"pos": Vector3(9.5, 13.0, -28.0), "rot_y": -65.0},
	{"pos": Vector3(0.0, 9.5, -44.0), "rot_y": 15.0},
	{"pos": Vector3(-4.0, 5.5, -18.0), "rot_y": -20.0},
]
const TRIGGER_RADIUS := 2.7

var active: bool = false
var started: bool = false
var finished: bool = false
var score: int = 0
var time_limit_s: float = 120.0
var time_left_s: float = 120.0
var next_cp: int = 0
var photos_awarded: int = 0
var medal: String = ""

var _pivots: Array[Node3D] = []
var _meshes: Array[MeshInstance3D] = []
var _mat_next: StandardMaterial3D
var _mat_pending: StandardMaterial3D
var _mat_done: StandardMaterial3D
var _anim_t: float = 0.0

func _ready() -> void:
	visible = false
	_mat_next = _make_mat(Color("ffc777"))
	_mat_pending = _make_mat(Color("38bdf8"))
	_mat_done = _make_mat(Color("22c55e"))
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

func set_active(enabled: bool, limit_s: float = 120.0) -> void:
	active = enabled
	visible = enabled
	if enabled:
		reset_run(limit_s)
	else:
		started = false
		finished = false
		score = 0
		next_cp = 0
		photos_awarded = 0
		medal = ""
		_refresh_materials()

func reset_run(limit_s: float = -1.0) -> void:
	if limit_s > 0.0:
		time_limit_s = limit_s
	time_left_s = time_limit_s
	started = false
	finished = false
	score = 0
	next_cp = 0
	photos_awarded = 0
	medal = ""
	_anim_t = 0.0
	for p in _pivots:
		p.scale = Vector3.ONE
	_refresh_materials()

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

	if finished:
		return {}
	if airborne and not started:
		started = true
	if started:
		time_left_s = maxf(0.0, time_left_s - dt)
		if time_left_s <= 0.0:
			finished = true
			medal = _compute_medal()
			return {"event": "TIMEOUT"}

	if next_cp < CHECKPOINTS.size():
		var target_pos: Vector3 = CHECKPOINTS[next_cp]["pos"]
		if drone_pos.distance_to(target_pos) <= TRIGGER_RADIUS:
			next_cp += 1
			score += 150
			_refresh_materials()
			return {
				"event": "CHECKPOINT",
				"cp": next_cp,
				"total": CHECKPOINTS.size(),
				"all_done": next_cp >= CHECKPOINTS.size(),
			}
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
	if not active or finished or next_cp < CHECKPOINTS.size():
		return ""
	finished = true
	var landing_bonus := 250 if (dist_home <= 1.8 and touch_speed <= 2.2) else 100
	var time_bonus := maxi(0, int(time_left_s) * 2)
	score += landing_bonus + time_bonus
	medal = _compute_medal()
	return "GAME FINALIZADO • MEDALHA %s • %d PTS (Pouso +%d, Tempo +%d)" % [medal, score, landing_bonus, time_bonus]

func get_snapshot(drone_pos: Vector3, home_pos: Vector3) -> Dictionary:
	var dist := 0.0
	var rel := Vector2.ZERO
	if active and next_cp < CHECKPOINTS.size():
		var cp_pos: Vector3 = CHECKPOINTS[next_cp]["pos"]
		dist = drone_pos.distance_to(cp_pos)
		rel = Vector2(cp_pos.x - home_pos.x, cp_pos.z - home_pos.z)
	return {
		"active": active,
		"started": started,
		"finished": finished,
		"score": score,
		"time_left_s": time_left_s,
		"next_cp": next_cp,
		"total_cp": CHECKPOINTS.size(),
		"medal": medal,
		"next_cp_dist": dist,
		"next_cp_rel": rel,
	}
