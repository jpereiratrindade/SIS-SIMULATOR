extends Node3D
const RC = preload("res://rc_input.gd")
const VisualWorld = preload("res://visual_world.gd")
const ProHUD = preload("res://pro_hud.gd")
const MAX_ALT := 120.0
const DEAD := 0.07
const GIMBAL_MIN := -90.0
const GIMBAL_MAX := 30.0
const ZOOM_MIN := 1.0
const ZOOM_MAX := 4.0

var rc: RC = RC.new()
var drone := Node3D.new()
var body := Node3D.new()
var camera := Camera3D.new()
var hud := ProHUD.new()
var visuals := VisualWorld.new()
var last_view := -1
var orbit_angle := 0.0
var ground: MeshInstance3D
var source := "RC2"
var armed := false
var airborne := false
var velocity := Vector3.ZERO
var heading := 0.0
var view := 0
var mode := 1
var scene_name := "Campo experimental"
var spawn := Vector3(0, 0.25, 0)
var last_input := Vector4.ZERO
var floor_y := 0.25
var speed_modes := [2.0, 6.0, 12.0]
var mode_names := ["CINE", "NORMAL", "SPORT"]

var gimbal_deg := -7.0
var zoom_factor := 1.0
var flight_pause := false
var rth_active := false
var rth_phase := "IDLE"
var rth_altitude_m := 20.0
var recording := false
var record_elapsed := 0.0
var focus_locked := false
var photo_count := 0
var photo_flash := 0.0
var status_toast := ""
var status_toast_timer := 0.0
var c1_action := "gimbal_recenter_90"
var c2_action := "cycle_camera"
var stick_mode := "mode2"
var csc_progress := 0.0
var csc_timer := 0.0
var csc_latched := false
var _seen_seqs: Dictionary = {}
var _seqs_initialized := false

func _ready() -> void:
	add_child(rc)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("91bed9")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("dce8f1")
	e.ambient_light_energy = 0.8
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	ground = _box(self, Vector3(400, 0.15, 400), Vector3(0, -0.075, 0), Color("68834e"))
	var pad := _box(self, Vector3(3, 0.03, 3), Vector3(0, 0.015, 0), Color("66717b"))
	pad.name = "HomePad"
	_box(pad, Vector3(0.15, 0.03, 2), Vector3(0, 0.03, 0), Color.WHITE)
	_box(pad, Vector3(2, 0.03, 0.15), Vector3(0, 0.03, 0), Color.WHITE)
	for i in range(1, 7):
		_box(self, Vector3(0.4, 1.5, 0.4), Vector3(-12, 0.75, -i * 10), Color("d8c496"))
	add_child(drone)
	drone.add_child(body)
	add_child(visuals)
	visuals.build_environment(e, sun, ground, pad)
	visuals.build_drone(body)
	visuals.set_gimbal_pitch(gimbal_deg)
	add_child(camera)
	camera.current = true
	camera.far = 1200
	camera.fov = 80
	if not _load_args():
		get_tree().quit(2)
		return
	drone.position = spawn
	_build_hud()
	if "--smoke-test" in OS.get_cmdline_user_args():
		call_deferred("_smoke_test")

func _smoke_test() -> void:
	if visuals.rotors.size() != 4 or not is_instance_valid(hud) or not is_instance_valid(visuals.gimbal_pivot):
		push_error("FLIGHT_EXP00_B_SMOKE_FAILED")
		get_tree().quit(3)
		return
	visuals.set_gimbal_pitch(-45.0)
	zoom_factor = 2.0
	_execute_action("cycle_mode", true)
	_execute_action("gimbal_recenter_90", true)
	_execute_action("zoom_reset", true)
	for i in range(4):
		view = i
		await get_tree().physics_frame
		await get_tree().process_frame
	view = 0
	print("FLIGHT_SMOKE_READY scene=", scene_name)
	print("FLIGHT_EXP00_B_READY cameras=4 rotors=", visuals.rotors.size())
	print("FLIGHT_RC2_FULL_READY")
	get_tree().quit(0)

func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	node.material_override = mat
	parent.add_child(node)
	node.position = pos
	return node

func _load_args() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scene="):
			var path := arg.trim_prefix("--scene=")
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			if not path.is_absolute_path() or path.get_extension().to_lower() != "glb" or doc.append_from_file(path, state) != OK:
				push_error("GLB inválido: " + path)
				return false
			var imported := doc.generate_scene(state)
			if imported == null:
				push_error("GLB sem cena")
				return false
			add_child(imported)
			ground.hide()
			visuals.hide()
			get_node("HomePad").hide()
			for child in get_children():
				if child is MeshInstance3D and child != imported:
					child.hide()
			scene_name = path.get_file() + " (visual; sem colisão)"

	return true

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)

func _toast(msg: String) -> void:
	status_toast = msg
	status_toast_timer = 2.4

func _toggle_arm() -> void:
	if armed:
		if not airborne:
			armed = false
			rth_active = false
			rth_phase = "IDLE"
			flight_pause = false
			_toast("MOTORES DESARMADOS")
		else:
			_toast("POUSE ANTES DE DESARMAR")
	elif (source == "TECLADO" or rc.fresh()) and _input_axes().length() < 0.12:
		armed = true
		flight_pause = false
		_toast("MOTORES ARMADOS")

func _handle_csc_toggle() -> void:
	if armed:
		if not airborne:
			armed = false
			rth_active = false
			rth_phase = "IDLE"
			flight_pause = false
			_toast("CSC: MOTORES DESARMADOS")
	elif source == "RC2" and rc.fresh():
		armed = true
		flight_pause = false
		_toast("CSC: MOTORES ARMADOS")

func _toggle_flight_pause() -> void:
	if rth_active:
		rth_active = false
		rth_phase = "IDLE"
	flight_pause = not flight_pause
	_toast("FLIGHT PAUSE ATIVO" if flight_pause else "FLIGHT PAUSE LIBERADO")

func _start_rth() -> void:
	if not armed or not airborne:
		rth_active = false
		rth_phase = "IDLE"
		_toast("RTH DISPONÍVEL APENAS EM VOO")
		return
	flight_pause = false
	rth_active = true
	var dist := Vector2(spawn.x - drone.position.x, spawn.z - drone.position.z).length()
	rth_phase = "DESCEND" if dist <= 2.5 else "CLIMB"
	_toast("RTH ATIVO -> HOME (%.0fm)" % rth_altitude_m)

func _cancel_rth(reason: String) -> void:
	if rth_active:
		rth_active = false
		rth_phase = "IDLE"
		_toast(reason)

func _capture_photo(dry_run: bool = false) -> void:
	photo_count += 1
	photo_flash = 1.0
	_toast("FOTO #%d CAPTURADA" % photo_count)
	if dry_run or DisplayServer.get_name() == "headless":
		return
	var pic_dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join("SIS-SIMULATOR")
	DirAccess.make_dir_recursive_absolute(pic_dir)
	var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	var file_path := pic_dir.path_join("rc2_%s_%03d.png" % [stamp, photo_count])
	var tex := get_viewport().get_texture()
	if tex != null:
		var img := tex.get_image()
		if img != null:
			img.save_png(file_path)

func _toggle_record() -> void:
	recording = not recording
	if recording:
		record_elapsed = 0.0
		_toast("GRAVAÇÃO INICIADA")
	else:
		_toast("GRAVAÇÃO FINALIZADA")

func _reset_drone() -> void:
	armed = false
	airborne = false
	flight_pause = false
	rth_active = false
	rth_phase = "IDLE"
	velocity = Vector3.ZERO
	drone.position = spawn
	heading = 0.0
	last_view = -1
	_toast("DRONE REINICIADO NO HOME PAD")

func _execute_action(action: String, dry_run: bool = false) -> void:
	match action:
		"gimbal_recenter_90":
			gimbal_deg = -90.0 if absf(gimbal_deg) < 45.0 else 0.0
			visuals.set_gimbal_pitch(gimbal_deg)
			_toast("GIMBAL %.0f°" % gimbal_deg)
		"cycle_camera":
			view = (view + 1) % 4
			var views := ["EXTERNA", "FPV", "VLOS", "ORBITAL"]
			_toast("CÂMERA " + views[view])
		"toggle_hud":
			hud.details = not hud.details
		"flight_pause":
			_toggle_flight_pause()
		"toggle_rth":
			if rth_active:
				_cancel_rth("RTH CANCELADO")
			else:
				_start_rth()
		"take_photo":
			_capture_photo(dry_run)
		"toggle_record":
			_toggle_record()
		"cycle_mode":
			mode = (mode + 1) % 3
			_toast("MODO " + mode_names[mode])
		"zoom_reset":
			zoom_factor = 1.0
			_toast("ZOOM 1.0x")

func _sync_bridge_rc2() -> void:
	if not rc.bridge_online or rc.rc2.is_empty():
		return
	var rc2: Dictionary = rc.rc2
	rth_altitude_m = clampf(float(rc2.get("rth_altitude_m", rth_altitude_m)), 5.0, 120.0)
	c1_action = str(rc2.get("c1_action", c1_action))
	c2_action = str(rc2.get("c2_action", c2_action))
	stick_mode = str(rc2.get("stick_mode", stick_mode))
	focus_locked = bool(rc2.get("focus_locked", focus_locked))
	csc_progress = float(rc2.get("csc_progress", 0.0))

	var seq_keys := [
		"flight_mode_seq",
		"flight_pause_seq",
		"rth_seq",
		"record_seq",
		"photo_seq",
		"gimbal_preset_seq",
		"camera_seq",
		"hud_seq",
		"zoom_reset_seq",
		"arm_seq",
		"reset_seq",
		"csc_seq",
	]

	if not _seqs_initialized:
		for k in seq_keys:
			_seen_seqs[k] = int(rc2.get(k, 0))
		var init_mode := mode_names.find(str(rc2.get("flight_mode", "NORMAL")))
		if init_mode >= 0:
			mode = init_mode
		recording = bool(rc2.get("recording", false))
		photo_count = int(rc2.get("photo_count", 0))
		_seqs_initialized = true
		return

	if int(rc2.get("flight_mode_seq", 0)) != int(_seen_seqs.get("flight_mode_seq", 0)):
		_seen_seqs["flight_mode_seq"] = int(rc2.get("flight_mode_seq", 0))
		var m_idx := mode_names.find(str(rc2.get("flight_mode", "NORMAL")))
		if m_idx >= 0:
			mode = m_idx
			_toast("MODO " + mode_names[mode])

	if int(rc2.get("flight_pause_seq", 0)) != int(_seen_seqs.get("flight_pause_seq", 0)):
		_seen_seqs["flight_pause_seq"] = int(rc2.get("flight_pause_seq", 0))
		_toggle_flight_pause()

	if int(rc2.get("rth_seq", 0)) != int(_seen_seqs.get("rth_seq", 0)):
		_seen_seqs["rth_seq"] = int(rc2.get("rth_seq", 0))
		if bool(rc2.get("rth_active", false)):
			_start_rth()
		else:
			_cancel_rth("RTH CANCELADO")

	if int(rc2.get("record_seq", 0)) != int(_seen_seqs.get("record_seq", 0)):
		_seen_seqs["record_seq"] = int(rc2.get("record_seq", 0))
		recording = bool(rc2.get("recording", false))
		if recording:
			record_elapsed = 0.0
			_toast("GRAVAÇÃO INICIADA")
		else:
			_toast("GRAVAÇÃO FINALIZADA")

	if int(rc2.get("photo_seq", 0)) != int(_seen_seqs.get("photo_seq", 0)):
		_seen_seqs["photo_seq"] = int(rc2.get("photo_seq", 0))
		_capture_photo(false)

	if int(rc2.get("gimbal_preset_seq", 0)) != int(_seen_seqs.get("gimbal_preset_seq", 0)):
		_seen_seqs["gimbal_preset_seq"] = int(rc2.get("gimbal_preset_seq", 0))
		gimbal_deg = -90.0 if str(rc2.get("gimbal_preset", "center")) == "nadir" else 0.0
		visuals.set_gimbal_pitch(gimbal_deg)
		_toast("GIMBAL %.0f°" % gimbal_deg)

	if int(rc2.get("camera_seq", 0)) != int(_seen_seqs.get("camera_seq", 0)):
		_seen_seqs["camera_seq"] = int(rc2.get("camera_seq", 0))
		_execute_action("cycle_camera")

	if int(rc2.get("hud_seq", 0)) != int(_seen_seqs.get("hud_seq", 0)):
		_seen_seqs["hud_seq"] = int(rc2.get("hud_seq", 0))
		hud.details = not hud.details

	if int(rc2.get("zoom_reset_seq", 0)) != int(_seen_seqs.get("zoom_reset_seq", 0)):
		_seen_seqs["zoom_reset_seq"] = int(rc2.get("zoom_reset_seq", 0))
		zoom_factor = 1.0
		_toast("ZOOM 1.0x")

	if int(rc2.get("arm_seq", 0)) != int(_seen_seqs.get("arm_seq", 0)):
		_seen_seqs["arm_seq"] = int(rc2.get("arm_seq", 0))
		_toggle_arm()

	if int(rc2.get("reset_seq", 0)) != int(_seen_seqs.get("reset_seq", 0)):
		_seen_seqs["reset_seq"] = int(rc2.get("reset_seq", 0))
		_reset_drone()

	if int(rc2.get("csc_seq", 0)) != int(_seen_seqs.get("csc_seq", 0)):
		_seen_seqs["csc_seq"] = int(rc2.get("csc_seq", 0))
		_handle_csc_toggle()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_1, KEY_2:
			if not airborne:
				source = "RC2" if event.physical_keycode == KEY_1 else "TECLADO"
				armed = false
				flight_pause = false
				rth_active = false
				rth_phase = "IDLE"
		KEY_SPACE:
			if rth_active:
				_cancel_rth("RTH CANCELADO")
			elif armed and airborne:
				_toast("POUSE ANTES DE DESARMAR")
			else:
				_toggle_arm()
		KEY_C:
			_execute_action("cycle_camera")
		KEY_F1:
			hud.details = not hud.details
		KEY_F2:
			_execute_action(c1_action)
		KEY_F3:
			_execute_action(c2_action)
		KEY_M:
			_execute_action("cycle_mode")
		KEY_P:
			_toggle_flight_pause()
		KEY_H:
			_execute_action("toggle_rth")
		KEY_G:
			_execute_action("gimbal_recenter_90")
		KEY_F:
			focus_locked = not focus_locked
			_toast("FOCO AF TRAVADO" if focus_locked else "FOCO AF LIVRE")
		KEY_K:
			_capture_photo(false)
		KEY_V:
			_toggle_record()
		KEY_R:
			_reset_drone()
		KEY_ESCAPE:
			get_tree().quit()

func _input_axes() -> Vector4:
	if source == "RC2":
		return rc.axes if rc.fresh() else Vector4.ZERO
	return Vector4(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)),
		float(Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_DOWN)),
		float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
	)

func _dead(x: float) -> float:
	return 0.0 if absf(x) <= DEAD else signf(x) * (absf(x) - DEAD) / (1.0 - DEAD)

func _compute_rth_target(dt: float) -> Vector3:
	var to_home := Vector2(spawn.x - drone.position.x, spawn.z - drone.position.z)
	var dist := to_home.length()
	var current_alt := drone.position.y - floor_y
	var desired_heading := heading

	if rth_phase == "CLIMB":
		if dist <= 2.5:
			rth_phase = "DESCEND"
		elif current_alt >= rth_altitude_m - 0.6:
			rth_phase = "RETURN"
		else:
			return Vector3(0.0, 3.0, 0.0)

	if rth_phase == "RETURN":
		if dist <= 1.2:
			rth_phase = "DESCEND"
		else:
			var dir2 := to_home / maxf(dist, 0.001)
			desired_heading = atan2(-dir2.x, -dir2.y)
			heading = lerp_angle(heading, desired_heading, minf(dt * 2.5, 1.0))
			drone.rotation.y = heading
			var horiz_speed := minf(dist * 1.4, 8.0)
			var alt_err := rth_altitude_m - current_alt
			return Vector3(dir2.x * horiz_speed, clampf(alt_err * 1.2, -2.0, 2.5), dir2.y * horiz_speed)

	# DESCEND
	var center_vel := Vector2.ZERO
	if dist > 0.08:
		center_vel = to_home.limit_length(1.5) * 1.6
	if drone.position.y <= floor_y + 0.04 and velocity.y <= 0.1:
		armed = false
		rth_active = false
		rth_phase = "IDLE"
		_toast("RTH CONCLUÍDO NO HOME PAD")
		return Vector3.ZERO
	return Vector3(center_vel.x, -2.2, center_vel.y)

func _physics_process(dt: float) -> void:
	_sync_bridge_rc2()

	if status_toast_timer > 0.0:
		status_toast_timer = maxf(0.0, status_toast_timer - dt)
		if status_toast_timer == 0.0:
			status_toast = ""
	photo_flash = maxf(0.0, photo_flash - dt * 3.5)
	if recording:
		record_elapsed += dt

	if (source == "RC2" and not rc.fresh()) or not get_window().has_focus():
		armed = false
		flight_pause = false
		if rth_active:
			_cancel_rth("RTH INTERROMPIDO (FAILSAFE)")

	var raw_sticks := _input_axes()
	if rth_active and raw_sticks.length() > 0.55:
		_cancel_rth("RTH INTERROMPIDO PELO PILOTO")
	if flight_pause and raw_sticks.length() > 0.20:
		flight_pause = false
		_toast("FLIGHT PAUSE LIBERADO")

	# Gimbal tilt (left dial or [ / ]) and Zoom (right dial or - / =)
	var dial_l: float = float(rc.dials.x) if (source == "RC2" and rc.fresh()) else 0.0
	var dial_r: float = float(rc.dials.y) if (source == "RC2" and rc.fresh()) else 0.0
	var key_gimbal := float(Input.is_physical_key_pressed(KEY_BRACKETRIGHT)) - float(Input.is_physical_key_pressed(KEY_BRACKETLEFT))
	var key_zoom := float(Input.is_physical_key_pressed(KEY_EQUAL)) - float(Input.is_physical_key_pressed(KEY_MINUS))
	var gimbal_rate: float = (dial_l if absf(dial_l) > 0.06 else 0.0) + key_gimbal
	var zoom_rate: float = (dial_r if absf(dial_r) > 0.06 else 0.0) + key_zoom
	if gimbal_rate != 0.0:
		gimbal_deg = clampf(gimbal_deg + gimbal_rate * 65.0 * dt, GIMBAL_MIN, GIMBAL_MAX)
	visuals.set_gimbal_pitch(gimbal_deg)
	if zoom_rate != 0.0:
		zoom_factor = clampf(zoom_factor + zoom_rate * 1.8 * dt, ZOOM_MIN, ZOOM_MAX)

	last_input = raw_sticks if armed else Vector4.ZERO
	var a := Vector4(_dead(last_input.x), _dead(last_input.y), _dead(last_input.z), _dead(last_input.w))
	var target := Vector3.ZERO
	var accel := 5.0

	if armed and rth_active:
		target = _compute_rth_target(dt)
		accel = 6.0
	elif armed and flight_pause:
		target = Vector3.ZERO
		accel = 8.5
	elif armed:
		heading -= a.w * 1.5 * dt
		drone.rotation.y = heading
		var planar: Vector3 = Vector3(a.x, 0, -a.y).limit_length() * float(speed_modes[mode])
		planar = planar.rotated(Vector3.UP, heading)
		target = Vector3(planar.x, a.z * 3.0, planar.z)
		if not airborne and a.z <= 0.0:
			target = Vector3.ZERO

	velocity = velocity.move_toward(target, accel * dt)
	drone.position += velocity * dt
	drone.position.y = clampf(drone.position.y, floor_y, MAX_ALT)
	if drone.position.y <= floor_y and velocity.y <= 0:
		velocity.y = 0
		drone.position.y = floor_y
		airborne = false
	else:
		airborne = drone.position.y > floor_y + 0.01
	if drone.position.y >= MAX_ALT and velocity.y > 0:
		velocity.y = 0
	var tilt_x := 0.0 if (flight_pause or rth_active) else a.x
	var tilt_y := 0.0 if (flight_pause or rth_active) else a.y
	body.rotation.z = lerpf(body.rotation.z, -tilt_x * 0.22, minf(dt * 5, 1))
	body.rotation.x = lerpf(body.rotation.x, -tilt_y * 0.22, minf(dt * 5, 1))
	visuals.animate_rotors(dt, armed or airborne)
	_update_camera(dt)
	var views := ["EXTERNA", "FPV", "VLOS", "ORBITAL"]
	var age := "—" if rc.last_fresh < 0 else "%d ms" % (Time.get_ticks_msec() - rc.last_fresh)
	hud.update_display({
		"scene": scene_name,
		"source": source,
		"mode": mode_names[mode],
		"camera": views[view],
		"armed": armed,
		"airborne": airborne,
		"fresh": rc.fresh(),
		"valid": rc.valid,
		"packet": rc.last_packet,
		"age": age,
		"raw_axes": rc.axes,
		"dials": rc.dials,
		"fps": Engine.get_frames_per_second(),
		"alt": drone.position.y - floor_y,
		"speed": velocity.length(),
		"distance": Vector2(drone.position.x - spawn.x, drone.position.z - spawn.z).length(),
		"heading": fposmod(rad_to_deg(-heading), 360.0),
		"gimbal_deg": gimbal_deg,
		"zoom_factor": zoom_factor,
		"flight_pause": flight_pause,
		"rth_active": rth_active,
		"rth_phase": rth_phase,
		"recording": recording,
		"record_elapsed": record_elapsed,
		"focus_locked": focus_locked,
		"photo_count": photo_count,
		"photo_flash": photo_flash,
		"toast": status_toast,
		"stick_mode": stick_mode,
		"c1_action": c1_action,
		"c2_action": c2_action,
		"csc_progress": csc_progress,
	})

func _update_camera(dt: float) -> void:
	body.visible = view != 1
	var snap := last_view != view
	last_view = view
	var weight := 1.0 if snap else 1.0 - exp(-8.0 * dt)
	if view == 0:
		camera.fov = clampf(72.0 / zoom_factor, 16.0, 80.0)
		var target := drone.position + Vector3(0, 1.65, 3.8).rotated(Vector3.UP, heading)
		camera.position = camera.position.lerp(target, weight)
		camera.look_at(drone.position + Vector3(0, 0, -0.8).rotated(Vector3.UP, heading))
	elif view == 1:
		camera.fov = clampf(80.0 / zoom_factor, 16.0, 80.0)
		camera.position = drone.position + Vector3(0, -0.045, -0.23).rotated(Vector3.UP, heading)
		camera.rotation = Vector3(deg_to_rad(gimbal_deg), heading, 0)
	elif view == 2:
		camera.fov = clampf(55.0 / zoom_factor, 16.0, 80.0)
		camera.position = Vector3(0, 1.7, 4)
		if camera.position.distance_to(drone.position) > 0.05:
			camera.look_at(drone.position)
	else:
		camera.fov = 66
		orbit_angle += dt * 0.35
		var target := drone.position + Vector3(0, 1.4, 3.0).rotated(Vector3.UP, orbit_angle)
		camera.position = camera.position.lerp(target, weight)
		camera.look_at(drone.position)
