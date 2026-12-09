extends RefCounted
## Daily drone operator challenge systems: battery, wind, GNSS/ATTI, O4 link, APAS/obstacles, and scenarios.

const WIND_SPEEDS := [0.0, 4.0, 8.0, 12.0]
const WIND_LABELS := ["CALMO", "BRISA", "MODERADO", "FORTE"]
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

func step_wind(dt: float) -> void:
	wind_time += dt
	var base: float = float(WIND_SPEEDS[clampi(wind_level, 0, WIND_SPEEDS.size() - 1)])
	if base <= 0.01:
		wind_speed_ms = 0.0
		current_wind = Vector3.ZERO
		high_wind_warning = false
		return
	var gust := 1.0 + 0.20 * sin(wind_time * 0.85) + 0.08 * sin(wind_time * 2.3)
	var ang := deg_to_rad(wind_dir_deg + 10.0 * sin(wind_time * 0.55))
	wind_speed_ms = base * gust
	current_wind = Vector3(sin(ang), 0.0, -cos(ang)) * wind_speed_ms
	high_wind_warning = wind_speed_ms >= 10.0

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

func apply_scenario(name: String, floor_y: float) -> Dictionary:
	scenario = name if name in SCENARIO_ORDER else "LIVRE"
	reset_session()
	match scenario:
		"INSPECAO_FOTO":
			wind_level = 1
			wind_dir_deg = 60.0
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
			wind_level = 3
			wind_dir_deg = 300.0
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
			wind_level = 2
			wind_dir_deg = 90.0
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
			wind_level = 2
			wind_dir_deg = 210.0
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
			wind_level = 1
			wind_dir_deg = 135.0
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
			wind_level = 0
			wind_dir_deg = 45.0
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
