extends RefCounted
## Daily drone operator challenge systems: battery, wind, GNSS/ATTI, O4 link, APAS/obstacles, and scenarios.

const WIND_SPEEDS := [0.0, 4.0, 8.0, 12.0]
const WIND_LABELS := ["CALMO", "BRISA", "MODERADO", "FORTE"]
const WIND_PROFILES := ["CALMO", "BRISA", "MODERADO", "FORTE", "ALEATORIO"]
const GUST_LABELS := ["OFF", "SUAVES", "FORTES", "ALEATÓRIAS"]
const SCENARIO_ORDER := ["LIVRE", "INSPECAO_FOTO", "VENTO_RTH", "FALHA_GNSS", "BATERIA_CRITICA", "VLOS_NOSE_IN"]

var battery_pct: float = 100.0
var voltage: float = 16.8
var rth_reserve_pct: float = 18.0
var smart_rth_countdown: float = -1.0
var smart_rth_dismissed: bool = false
var critical_autoland: bool = false
var battery_empty: bool = false

var wind_level: int = 0
var wind_dir_deg: float = 45.0
var wind_time: float = 0.0
var wind_speed_ms: float = 0.0
var current_wind: Vector3 = Vector3.ZERO
var high_wind_warning: bool = false
var wind_profile: String = "CALMO"
var wind_random_enabled: bool = false
var custom_wind_speed_ms: float = -1.0
var gust_mode: int = 1
var gust_active: bool = false
var gust_strength_ms: float = 0.0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _base_speed_curr: float = 0.0
var _speed_target_ms: float = 0.0
var _speed_change_timer: float = 0.0
var _dir_target_deg: float = 45.0
var _dir_change_timer: float = 0.0
var _gust_cooldown: float = 3.5
var _gust_dur: float = 0.0
var _gust_t: float = 0.0
var _gust_peak: float = 0.0
var _gust_dir_shift: float = 0.0

func _init() -> void:
	_rng.randomize()

var gnss_enabled: bool = true
var satellites: int = 18
var failsafe_action: String = "RTH"
var signal_pct: float = 100.0
var signal_loss_timer: float = 0.0
var signal_failsafe_triggered: bool = false

var apas_enabled: bool = true
var obstacles: Array[Dictionary] = []

var camera_mode: String = "PHOTO"
var photo_interval_s: int = 0
var interval_accum: float = 0.0
var sd_free_gb: float = 64.0
var clips_count: int = 0
var total_rec_s: float = 0.0

var scenario: String = "LIVRE"
var mission_goal: String = "Voo livre — pratique sticks, Foto, Filmagem e Home."
var collisions: int = 0
var flight_time_s: float = 0.0
var max_alt_m: float = 0.0
var max_dist_m: float = 0.0
var last_landing_speed: float = 0.0
var last_landing_home_dist: float = 0.0
var debrief_text: String = ""

func reset_session() -> void:
	battery_pct = 100.0
	voltage = 16.8
	rth_reserve_pct = 18.0
	smart_rth_countdown = -1.0
	smart_rth_dismissed = false
	critical_autoland = false
	battery_empty = false
	signal_pct = 100.0
	signal_loss_timer = 0.0
	signal_failsafe_triggered = false
	interval_accum = 0.0
	collisions = 0
	flight_time_s = 0.0
	max_alt_m = 0.0
	max_dist_m = 0.0
	debrief_text = ""

func set_battery(pct: float) -> void:
	battery_pct = clampf(pct, 0.0, 100.0)
	voltage = lerpf(13.2, 16.8, battery_pct / 100.0)
	battery_empty = battery_pct <= 0.0
	critical_autoland = battery_pct <= 10.0 and battery_pct > 0.0
	if battery_pct > 25.0:
		smart_rth_countdown = -1.0
		smart_rth_dismissed = false

func step_battery(dt: float, armed: bool, airborne: bool, velocity: Vector3, mode_idx: int, wind_ms: float, dist_home: float) -> String:
	rth_reserve_pct = clampf(12.0 + dist_home * 0.08 + wind_ms * 0.6, 12.0, 45.0)
	if armed:
		var horiz := Vector2(velocity.x, velocity.z).length()
		var climb := maxf(0.0, velocity.y)
		var mode_mul := 1.35 if mode_idx == 2 else (0.9 if mode_idx == 0 else 1.0)
		var drain_rate := (0.28 + horiz * 0.035 + climb * 0.11 + wind_ms * 0.015) * mode_mul
		battery_pct = maxf(0.0, battery_pct - drain_rate * dt)
	voltage = lerpf(13.2, 16.8, clampf(battery_pct / 100.0, 0.0, 1.0))

	if battery_pct <= 0.0:
		battery_empty = true
		critical_autoland = false
		smart_rth_countdown = -1.0
		return "BATTERY_EMPTY"

	if airborne and battery_pct <= 10.0:
		smart_rth_countdown = -1.0
		if not critical_autoland:
			critical_autoland = true
			return "CRITICAL_AUTOLAND"
		return ""

	critical_autoland = false
	if airborne and not smart_rth_dismissed and battery_pct <= maxf(25.0, rth_reserve_pct):
		if smart_rth_countdown < 0.0:
			smart_rth_countdown = 10.0
		else:
			smart_rth_countdown -= dt
			if smart_rth_countdown <= 0.0:
				smart_rth_countdown = -1.0
				smart_rth_dismissed = true
				return "TRIGGER_SMART_RTH"
	else:
		if battery_pct > maxf(25.0, rth_reserve_pct) + 1.0:
			smart_rth_countdown = -1.0
	return ""

func set_wind_speed_custom(speed_ms: float) -> void:
	custom_wind_speed_ms = snappedf(clampf(speed_ms, 0.0, 25.0), 0.1)
	wind_random_enabled = false
	_base_speed_curr = custom_wind_speed_ms
	_speed_target_ms = custom_wind_speed_ms
	if custom_wind_speed_ms <= 0.05:
		wind_level = 0
		wind_profile = "CALMO"
		gust_active = false
		gust_strength_ms = 0.0
		_gust_dur = 0.0
		_gust_t = 0.0
	else:
		if custom_wind_speed_ms <= 5.5:
			wind_level = 1
		elif custom_wind_speed_ms <= 10.0:
			wind_level = 2
		else:
			wind_level = 3
		wind_profile = "CUSTOM"
		_dir_target_deg = fposmod(wind_dir_deg + _rng.randf_range(-90.0, 90.0), 360.0)
		_dir_change_timer = _rng.randf_range(2.5, 6.0)

func set_wind_direction(dir_deg: float) -> void:
	wind_dir_deg = fposmod(dir_deg, 360.0)
	_dir_target_deg = wind_dir_deg
	_dir_change_timer = 4.0

func configure_wind(profile: String, new_gust_mode: int = -1) -> void:
	var p := profile.strip_edges().to_upper()
	if not (p in WIND_PROFILES):
		p = "CALMO"
	wind_profile = p
	custom_wind_speed_ms = -1.0
	match p:
		"CALMO":
			wind_random_enabled = false
			wind_level = 0
			_base_speed_curr = 0.0
			_speed_target_ms = 0.0
		"BRISA":
			wind_random_enabled = false
			wind_level = 1
			_base_speed_curr = 4.0
			_speed_target_ms = 4.0
		"MODERADO":
			wind_random_enabled = false
			wind_level = 2
			_base_speed_curr = 8.0
			_speed_target_ms = 8.0
		"FORTE":
			wind_random_enabled = false
			wind_level = 3
			_base_speed_curr = 12.0
			_speed_target_ms = 12.0
		"ALEATORIO":
			wind_random_enabled = true
			wind_level = 2
			_base_speed_curr = _rng.randf_range(2.2, 8.5)
			_speed_target_ms = _rng.randf_range(2.0, 12.0)
			_speed_change_timer = _rng.randf_range(4.0, 8.5)
			wind_dir_deg = _rng.randf_range(0.0, 359.0)
	if _base_speed_curr > 0.05:
		_dir_target_deg = fposmod(wind_dir_deg + _rng.randf_range(-90.0, 90.0), 360.0)
		_dir_change_timer = _rng.randf_range(2.5, 6.0)
	else:
		_dir_target_deg = wind_dir_deg
	if new_gust_mode >= 0:
		gust_mode = clampi(new_gust_mode, 0, GUST_LABELS.size() - 1)
	if gust_mode == 0 or wind_profile == "CALMO":
		gust_active = false
		gust_strength_ms = 0.0
		_gust_dur = 0.0
		_gust_t = 0.0
		_gust_cooldown = _rng.randf_range(2.5, 6.0)

func get_wind_profile_label() -> String:
	if custom_wind_speed_ms >= 0.0:
		return "CALMO" if custom_wind_speed_ms <= 0.05 else "%.1f m/s" % custom_wind_speed_ms
	if wind_random_enabled or wind_profile == "ALEATORIO":
		return "ALEATÓRIO"
	return WIND_LABELS[clampi(wind_level, 0, WIND_LABELS.size() - 1)]

func step_wind(dt: float, drone_pos: Vector3 = Vector3.ZERO) -> void:
	wind_time += dt
	if wind_random_enabled:
		_speed_change_timer -= dt
		if _speed_change_timer <= 0.0:
			_speed_target_ms = _rng.randf_range(1.5, 12.5)
			_speed_change_timer = _rng.randf_range(4.5, 10.5)
		_base_speed_curr = lerpf(_base_speed_curr, _speed_target_ms, clampf(dt * 0.45, 0.0, 1.0))
	else:
		var fixed_base: float = custom_wind_speed_ms if custom_wind_speed_ms >= 0.0 else float(WIND_SPEEDS[clampi(wind_level, 0, WIND_SPEEDS.size() - 1)])
		_base_speed_curr = fixed_base

	if _base_speed_curr <= 0.05 and gust_mode != 3:
		wind_speed_ms = 0.0
		current_wind = Vector3.ZERO
		gust_active = false
		gust_strength_ms = 0.0
		high_wind_warning = false
		return

	_dir_change_timer -= dt
	if _dir_change_timer <= 0.0:
		_dir_target_deg = fposmod(wind_dir_deg + _rng.randf_range(-115.0, 115.0), 360.0)
		_dir_change_timer = _rng.randf_range(3.5, 8.5)
	var d_diff := fposmod(_dir_target_deg - wind_dir_deg + 540.0, 360.0) - 180.0
	wind_dir_deg = fposmod(wind_dir_deg + d_diff * clampf(dt * 0.55, 0.0, 1.0), 360.0)

	# Stochastic burst gusts
	gust_strength_ms = 0.0
	var dir_shift := 0.0
	if gust_mode > 0 and (_base_speed_curr > 0.05 or gust_mode == 3):
		if _gust_dur > 0.0:
			_gust_t += dt
			if _gust_t >= _gust_dur:
				_gust_dur = 0.0
				_gust_t = 0.0
				gust_active = false
				_gust_cooldown = _rng.randf_range(2.2, 6.5) if gust_mode >= 2 else _rng.randf_range(4.5, 9.5)
			else:
				var u := _gust_t / _gust_dur
				var env := sin(u * PI)
				gust_strength_ms = _gust_peak * env
				dir_shift = _gust_dir_shift * env
				gust_active = gust_strength_ms >= 1.2
		else:
			gust_active = false
			_gust_cooldown -= dt
			if _gust_cooldown <= 0.0:
				_gust_dur = _rng.randf_range(1.6, 3.8)
				_gust_t = 0.0
				if gust_mode == 1:
					_gust_peak = _rng.randf_range(1.5, 3.5)
					_gust_dir_shift = _rng.randf_range(-18.0, 18.0)
				elif gust_mode == 2:
					_gust_peak = _rng.randf_range(3.5, 7.5)
					_gust_dir_shift = _rng.randf_range(-35.0, 35.0)
				else:
					_gust_peak = _rng.randf_range(1.8, 8.2)
					_gust_dir_shift = _rng.randf_range(-55.0, 55.0)
	else:
		gust_active = false

	# Altitude wind shear + gentle spatial eddy
	var alt_shear := 1.0 + clampf(maxf(0.0, drone_pos.y) / 55.0, 0.0, 0.35)
	var eddy := 1.0 + 0.14 * sin(wind_time * 0.75 + drone_pos.x * 0.08) + 0.09 * cos(wind_time * 1.45 + drone_pos.z * 0.08)
	var ang := deg_to_rad(wind_dir_deg + dir_shift + 8.0 * sin(wind_time * 0.50 + drone_pos.z * 0.05))
	wind_speed_ms = maxf(0.0, (_base_speed_curr * eddy + gust_strength_ms) * alt_shear)
	current_wind = Vector3(sin(ang), 0.0, -cos(ang)) * wind_speed_ms
	high_wind_warning = wind_speed_ms >= 10.0 or gust_strength_ms >= 4.2

func step_link(dt: float, dist_home: float) -> String:
	satellites = 18 if gnss_enabled else 0
	if signal_loss_timer > 0.0:
		signal_loss_timer = maxf(0.0, signal_loss_timer - dt)
		signal_pct = 0.0
		if not signal_failsafe_triggered:
			signal_failsafe_triggered = true
			return "SIGNAL_LOST"
		return ""
	signal_failsafe_triggered = false
	signal_pct = clampf(100.0 - maxf(0.0, dist_home - 90.0) * 0.35, 5.0, 100.0)
	return ""

func _obstacle_vector(pos: Vector3, obs: Dictionary) -> Dictionary:
	var kind: String = str(obs.get("type", "cylinder"))
	var c: Vector3 = obs.get("center", Vector3.ZERO)
	if kind == "cylinder":
		var r: float = float(obs.get("radius", 0.5))
		if str(obs.get("kind", "")) == "tree" and pos.y < float(obs.get("canopy_bottom", 1.2)):
			r = float(obs.get("trunk_radius", 0.28))
		var h: float = float(obs.get("height", 2.0))
		var cy := clampf(pos.y, c.y, c.y + h)
		var hvec := Vector2(pos.x - c.x, pos.z - c.z)
		var hlen := hvec.length()
		var closest_xz := Vector2(pos.x, pos.z)
		if hlen > r and hlen > 0.0001:
			closest_xz = Vector2(c.x, c.z) + (hvec / hlen) * r
		var closest := Vector3(closest_xz.x, cy, closest_xz.y)
		var diff := pos - closest
		var dist := diff.length()
		if hlen <= r and pos.y >= c.y and pos.y <= c.y + h:
			dist = 0.0
		var dir := diff.normalized() if dist > 0.0001 else Vector3(hvec.x, 0.0, hvec.y).normalized()
		return {"dist": dist, "out_dir": dir}

	# box: center is center of box, half_extents is Vector3
	var he: Vector3 = obs.get("half_extents", Vector3(0.5, 0.5, 0.5))
	var d := pos - c
	var clamped := Vector3(clampf(d.x, -he.x, he.x), clampf(d.y, -he.y, he.y), clampf(d.z, -he.z, he.z))
	var diff_box := d - clamped
	var dist_box := diff_box.length()
	var dir_box := diff_box.normalized() if dist_box > 0.0001 else Vector3(d.x, 0.0, d.z).normalized()
	return {"dist": dist_box, "out_dir": dir_box}

func sample_proximity(pos: Vector3, heading: float) -> Dictionary:
	var front := 99.9
	var back := 99.9
	var left := 99.9
	var right := 99.9
	var min_dist := 99.9
	var nearest_name := ""
	var collided := false
	var collision_name := ""

	var fwd := Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, heading)
	var rgt := Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, heading)

	for obs in obstacles:
		var res := _obstacle_vector(pos, obs)
		var d: float = float(res.get("dist", 99.9))
		var out_dir: Vector3 = res.get("out_dir", Vector3.ZERO)
		var name_str := str(obs.get("name", "Obstáculo"))
		if d < min_dist:
			min_dist = d
			nearest_name = name_str
		if d <= 0.38:
			collided = true
			collision_name = name_str
		if d < 12.0:
			var to_obs := -out_dir
			var f_dot := to_obs.dot(fwd)
			var r_dot := to_obs.dot(rgt)
			if absf(f_dot) >= absf(r_dot):
				if f_dot >= 0.0:
					front = minf(front, d)
				else:
					back = minf(back, d)
			else:
				if r_dot >= 0.0:
					right = minf(right, d)
				else:
					left = minf(left, d)

	return {
		"front": front,
		"back": back,
		"left": left,
		"right": right,
		"min_dist": min_dist,
		"nearest_name": nearest_name,
		"collided": collided,
		"collision_name": collision_name,
	}

func max_obstacle_height_along_path(from_pos: Vector3, to_pos: Vector3) -> float:
	var max_h := 0.0
	var p0 := Vector2(from_pos.x, from_pos.z)
	var p1 := Vector2(to_pos.x, to_pos.z)
	for obs in obstacles:
		var c: Vector3 = obs.get("center", Vector3.ZERO)
		var obs_xz := Vector2(c.x, c.z)
		var top_y := c.y + float(obs.get("height", 0.0))
		var radius := float(obs.get("radius", 0.5))
		if str(obs.get("type", "cylinder")) == "box":
			var he: Vector3 = obs.get("half_extents", Vector3(0.5, 0.5, 0.5))
			top_y = c.y + he.y
			radius = maxf(he.x, he.z)
		var seg := p1 - p0
		var seg_len_sq := seg.length_squared()
		var t := 0.0
		if seg_len_sq > 0.0001:
			t = clampf((obs_xz - p0).dot(seg) / seg_len_sq, 0.0, 1.0)
		var closest := p0 + seg * t
		if closest.distance_to(obs_xz) <= radius + 2.2:
			max_h = maxf(max_h, top_y)
	return max_h

func apply_apas_brake(pos: Vector3, target_vel: Vector3, mode_idx: int) -> Dictionary:
	if not apas_enabled or mode_idx == 2 or target_vel.length_squared() < 0.0001:
		return {"vel": target_vel, "braking": false}
	var out_vel := target_vel
	var braking := false
	for obs in obstacles:
		var res := _obstacle_vector(pos, obs)
		var d: float = float(res.get("dist", 99.9))
		if d >= 2.4:
			continue
		var out_dir: Vector3 = res.get("out_dir", Vector3.ZERO)
		var into_speed := out_vel.dot(-out_dir)
		if into_speed > 0.0:
			braking = true
			var scale := clampf((d - 0.65) / (2.4 - 0.65), 0.0, 1.0)
			out_vel += out_dir * into_speed * (1.0 - scale)
	return {"vel": out_vel, "braking": braking}

func apply_tree_avoidance(pos: Vector3, target_vel: Vector3, _mode_idx: int = 1) -> Dictionary:
	if not apas_enabled:
		return {"vel": target_vel, "avoiding": false, "tree_name": ""}
	var out_vel := target_vel
	var avoiding := false
	var tree_name := ""
	for obs in obstacles:
		if str(obs.get("kind", "")) != "tree":
			continue
		var c: Vector3 = obs.get("center", Vector3.ZERO)
		var canopy_top := float(obs.get("canopy_top", float(obs.get("height", 5.0))))
		if pos.y > canopy_top + 0.65:
			continue
		var safe_r := float(obs.get("canopy_radius", float(obs.get("radius", 1.6)) + 0.7)) + 0.90
		var hvec := Vector2(pos.x - c.x, pos.z - c.z)
		var hlen := hvec.length()
		if hlen >= safe_r:
			continue
		avoiding = true
		if tree_name.is_empty():
			tree_name = str(obs.get("name", "Árvore"))
		var away2 := (hvec / hlen) if hlen >= 0.05 else Vector2(1.0, 0.0)
		var away3 := Vector3(away2.x, 0.0, away2.y)
		var planar := Vector3(out_vel.x, 0.0, out_vel.z)
		var into_speed := planar.dot(-away3)
		if into_speed > 0.0:
			planar += away3 * into_speed
		var push_spd := lerpf(1.4, 5.0, clampf((safe_r - hlen) / safe_r, 0.0, 1.0))
		planar += away3 * push_spd
		out_vel.x = planar.x
		out_vel.z = planar.z
		if pos.y < canopy_top and out_vel.y > 0.0:
			out_vel.y = 0.0
	return {"vel": out_vel, "avoiding": avoiding, "tree_name": tree_name}

func apply_scenario(name: String, floor_y: float) -> Dictionary:
	scenario = name if name in SCENARIO_ORDER else "LIVRE"
	reset_session()
	match scenario:
		"INSPECAO_FOTO":
			wind_dir_deg = 60.0
			configure_wind("BRISA", 1)
			gnss_enabled = true
			apas_enabled = true
			mission_goal = "MISSÃO: Decole, aproxime-se da Torre de Inspeção (14m), faça 3 fotos (Dial L+/K) e filme o topo (Dial R-/V)."
			return {
				"pos": Vector3(0.0, floor_y, 0.0),
				"heading": 0.0,
				"view": 1,
				"armed": false,
				"toast": "CENÁRIO: INSPEÇÃO & FOTO",
			}
		"VENTO_RTH":
			wind_dir_deg = 300.0
			configure_wind("FORTE", 2)
			gnss_enabled = true
			apas_enabled = true
			mission_goal = "MISSÃO: Vento forte (12 m/s). Atenção à reserva RTH e à altura dos obstáculos no retorno!"
			return {
				"pos": Vector3(26.0, floor_y + 18.0, -45.0),
				"heading": 0.4,
				"view": 0,
				"armed": true,
				"toast": "CENÁRIO: VENTO FORTE + RTH (12 m/s)",
			}
		"FALHA_GNSS":
			wind_dir_deg = 90.0
			configure_wind("MODERADO", 1)
			gnss_enabled = false
			apas_enabled = true
			mission_goal = "MISSÃO: Falha de GNSS (MODO ATTI)! Sem freio automático de posição — compense a deriva do vento."
			return {
				"pos": Vector3(0.0, floor_y + 12.0, -18.0),
				"heading": 0.0,
				"view": 0,
				"armed": true,
				"toast": "CENÁRIO: FALHA GNSS — MODO ATTI",
			}
		"BATERIA_CRITICA":
			wind_dir_deg = 210.0
			configure_wind("MODERADO", 1)
			gnss_enabled = true
			apas_enabled = true
			set_battery(23.0)
			mission_goal = "MISSÃO: Bateria em 23% longe do Home! Decida entre Smart RTH ou pouso seguro antes de 10%."
			return {
				"pos": Vector3(-22.0, floor_y + 22.0, -58.0),
				"heading": 0.0,
				"view": 0,
				"armed": true,
				"toast": "CENÁRIO: BATERIA CRÍTICA (23%)",
			}
		"VLOS_NOSE_IN":
			wind_dir_deg = 135.0
			configure_wind("BRISA", 1)
			gnss_enabled = true
			apas_enabled = true
			mission_goal = "MISSÃO: Voo VLOS com o nariz apontado para você (comandos espelhados). Pouse no Home Pad!"
			return {
				"pos": Vector3(0.0, floor_y + 9.0, -18.0),
				"heading": PI,
				"view": 2,
				"armed": true,
				"toast": "CENÁRIO: VLOS NOSE-IN (Comandos Invertidos)",
			}
		_:
			wind_dir_deg = 45.0
			configure_wind("CALMO", 1)
			gnss_enabled = true
			apas_enabled = true
			mission_goal = "Voo livre — pratique sticks, Foto, Filmagem, Set Home e RTH."
			return {
				"pos": Vector3(0.0, floor_y, 0.0),
				"heading": 0.0,
				"view": 0,
				"armed": false,
				"toast": "CENÁRIO: VOO LIVRE",
			}

func build_debrief(dist_home: float, landing_speed: float) -> String:
	last_landing_speed = landing_speed
	last_landing_home_dist = dist_home
	var quality := "PRECISO" if dist_home <= 1.8 and landing_speed <= 1.5 else ("ACEITÁVEL" if dist_home <= 4.0 else "FORA DO PAD")
	debrief_text = "POUSO %s • %.1fm do Home • %.1fm/s • Colisões: %d" % [quality, dist_home, landing_speed, collisions]
	return debrief_text
