extends Node3D
const RC = preload("res://rc_input.gd")
const VisualWorld = preload("res://visual_world.gd")
const ProHUD = preload("res://pro_hud.gd")
const OpsSystems = preload("res://ops_systems.gd")
const TouchControls = preload("res://touch_controls.gd")
const AcademySync = preload("res://academy_sync.gd")
const GameMode = preload("res://game_mode.gd")
const GameUI = preload("res://game_ui.gd")
const GameAvatars = preload("res://game_avatars.gd")
const GameHall = preload("res://game_hall.gd")
const SoundFX = preload("res://sound_fx.gd")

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
var touch_ui := TouchControls.new()
var visuals := VisualWorld.new()
var ops: OpsSystems = OpsSystems.new()
var academy: AcademySync = AcademySync.new()
var game: GameMode = GameMode.new()
var game_ui: GameUI = GameUI.new()
var sfx: SoundFX = SoundFX.new()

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
var home_pos := Vector3(0, 0.25, 0)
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
var dial_trigger_mode := "off"
var _dial_l_extreme_t := 0.0
var _dial_r_extreme_t := 0.0
var csc_progress := 0.0
var _seen_seqs: Dictionary = {}
var _seqs_initialized := false

var academy_online := false
var academy_mode := ""
var academy_mode_label := ""
var academy_mission_title := ""
var academy_course := ""
var academy_student := ""
var _last_academy_seq := -1
var _last_copilot_seq := -1
var copilot_callout := ""
var copilot_callout_timer := 0.0
var local_game_mode := false
var audio_out_pref := "hdmi"
var _flight_trail: Array[Vector2] = []

func _ready() -> void:
	add_child(rc)
	add_child(academy)
	add_child(game)
	add_child(sfx)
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
	ops.obstacles = visuals.obstacles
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
	home_pos = spawn
	_build_hud()
	if "--smoke-test" in OS.get_cmdline_user_args():
		call_deferred("_smoke_test")
	else:
		sfx.configure_output(audio_out_pref)
		if "--game" in OS.get_cmdline_user_args():
			call_deferred("_enter_game_mode", false)

func _smoke_test() -> void:
	if visuals.rotors.size() != 4 or not is_instance_valid(hud) or not is_instance_valid(visuals.gimbal_pivot) or not is_instance_valid(touch_ui):
		push_error("FLIGHT_EXP00_B_SMOKE_FAILED")
		get_tree().quit(3)
		return
	visuals.set_gimbal_pitch(-45.0)
	zoom_factor = 2.0
	ops.step_wind(0.1)
	ops.step_battery(0.1, true, true, Vector3(2.0, 0.0, 0.0), 1, 4.0, 15.0)
	var prox := ops.sample_proximity(drone.position, heading)
	var apas := ops.apply_apas_brake(drone.position, Vector3(2.0, 0.0, -2.0), 1)
	if not prox.has("min_dist") or not apas.has("vel"):
		push_error("FLIGHT_OPS_CHALLENGES_FAILED")
		get_tree().quit(4)
		return
	_set_home()
	_execute_action("cycle_mode", true)
	_execute_action("gimbal_recenter_90", true)
	_execute_action("zoom_reset", true)
	_execute_action("take_photo", true)
	_execute_action("toggle_record", true)
	_execute_action("toggle_record", true)
	_apply_scenario("INSPECAO_FOTO")
	_apply_academy_state({
		"operation_mode": "demo",
		"operation_mode_label": "DEMONSTRAÇÃO",
		"scenario": "VENTO_RTH",
		"mission_title": "Vento forte e RTH",
		"mission_goal": "Teste Academy",
		"course_title": "Operação de drones",
		"student_alias": "Piloto Demo 01",
	}, true)
	if academy_mode != "demo" or ops.scenario != "VENTO_RTH":
		push_error("FLIGHT_ACADEMY_SYNC_FAILED")
		get_tree().quit(5)
		return
	_apply_academy_state({
		"operation_mode": "game",
		"operation_mode_label": "GAME",
		"scenario": "INSPECAO_FOTO",
		"mission_title": "Circuito 3D",
		"mission_goal": "Teste Game",
		"game_time_limit_s": 120,
	}, true)
	if not game.active:
		push_error("FLIGHT_GAME_MODE_ACTIVE_FAILED")
		get_tree().quit(6)
		return
	var cp_ev := game.step(0.1, Vector3(0.0, 5.0, -12.0), true)
	if game.next_cp != 1 or game.score != 150 or str(cp_ev.get("event", "")) != "CHECKPOINT":
		push_error("FLIGHT_GAME_MODE_CP_FAILED")
		get_tree().quit(7)
		return
	_apply_academy_state({
		"operation_mode": "course",
		"operation_mode_label": "CURSO",
		"scenario": "VENTO_RTH",
		"mission_title": "Vento forte",
		"mission_goal": "Teste Curso",
	}, true)
	if game.active or academy_mode != "course":
		push_error("FLIGHT_COURSE_MODE_FAILED")
		get_tree().quit(8)
		return
	_apply_copilot_cmd({"kind": "callout", "message": "Suba para 18m"})
	_apply_copilot_cmd({"kind": "wind", "value": 3})
	if copilot_callout != "Suba para 18m" or ops.wind_level != 3:
		push_error("FLIGHT_COPILOT_FAILED")
		get_tree().quit(9)
		return
	var m1 := sfx.toggle_mute()
	var m2 := sfx.toggle_mute()
	if not m1 or m2:
		push_error("FLIGHT_AUDIO_FAILED")
		get_tree().quit(10)
		return
	sfx.update_flight(true, true, 6.0, 4.0, 1, 2.0, 3.0)
	sfx.play_event("audio_test")
	if sfx.output_device_label.is_empty():
		push_error("FLIGHT_AUDIO_OUT_FAILED")
		get_tree().quit(20)
		return
	if hud.details:
		push_error("FLIGHT_HUD_DEFAULT_DETAILS_FAILED")
		get_tree().quit(21)
		return
	var test_tree_pos := Vector3.ZERO
	for obs in ops.obstacles:
		if str(obs.get("kind", "")) == "tree":
			var tc: Vector3 = obs.get("center", Vector3.ZERO)
			test_tree_pos = Vector3(tc.x + 0.5, 2.0, tc.z + 0.2)
			break
	var tree_av := ops.apply_tree_avoidance(test_tree_pos, Vector3.ZERO, 1)
	if not bool(tree_av.get("avoiding", false)) or Vector2(tree_av["vel"].x, tree_av["vel"].z).length() < 0.5:
		push_error("FLIGHT_TREE_AVOIDANCE_FAILED")
		get_tree().quit(22)
		return
	ops.configure_wind("ALEATORIO", 3)
	ops.step_wind(0.5, Vector3(5.0, 10.0, -15.0))
	if not ops.wind_random_enabled or ops.gust_mode != 3:
		push_error("FLIGHT_RANDOM_WIND_FAILED")
		get_tree().quit(23)
		return
	if not is_instance_valid(game_ui) or GameAvatars.get_all().size() != 6:
		push_error("FLIGHT_GAME_ARCADE_UI_FAILED")
		get_tree().quit(11)
		return
	var smoke_hof := "user://smoke_test_hof.json"
	var smoke_prof := "user://smoke_test_profile.json"
	game.hall.configure_paths(smoke_hof, smoke_prof)
	game.hall.load_all()
	game.set_active(true, 120.0)
	game.select_avatar("valkyrie")
	game.set_player_name("PILOTO SMOKE")
	game.set_wind_config("ALEATORIO", 3)
	game.start_run(120.0)
	var g_snap_smoke := game.get_snapshot(Vector3.ZERO, Vector3.ZERO)
	if game.phase != "PLAYING" or game.avatar_id != "valkyrie" or game.player_name != "PILOTO SMOKE" or str(g_snap_smoke.get("wind_profile", "")) != "ALEATORIO" or int(g_snap_smoke.get("gust_mode", -1)) != 3:
		push_error("FLIGHT_GAME_ARCADE_START_FAILED")
		get_tree().quit(12)
		return
	for idx in range(GameMode.CHECKPOINTS.size()):
		var cp_pos: Vector3 = GameMode.CHECKPOINTS[idx]["pos"]
		var ev := game.step(0.5, cp_pos, true)
		if str(ev.get("event", "")) != "CHECKPOINT":
			push_error("FLIGHT_GAME_ARCADE_CP_FAILED")
			get_tree().quit(13)
			return
		if idx == 0 and game.score != 150:
			push_error("FLIGHT_GAME_ARCADE_CP1_SCORE_FAILED")
			get_tree().quit(14)
			return
	if game.streak != 5 or game.on_photo() != 50:
		push_error("FLIGHT_GAME_ARCADE_STREAK_PHOTO_FAILED")
		get_tree().quit(15)
		return
	var land_msg := game.on_landing(0.4, 0.8)
	if land_msg.is_empty() or game.phase != "RESULTS" or game.outcome != "VICTORY" or not bool(game.last_record_result.get("in_hall", false)):
		push_error("FLIGHT_GAME_ARCADE_RESULTS_FAILED")
		get_tree().quit(16)
		return
	var check_hall := GameHall.new()
	check_hall.configure_paths(smoke_hof, smoke_prof)
	check_hall.load_all()
	var persisted := check_hall.get_entries()
	var found_smoke := false
	var prev_sc := 9999999
	for item in persisted:
		var sc_val := int(item.get("score", 0))
		if sc_val > prev_sc:
			push_error("FLIGHT_GAME_ARCADE_SORT_FAILED")
			get_tree().quit(17)
			return
		prev_sc = sc_val
		if str(item.get("player_name", "")) == "PILOTO SMOKE":
			found_smoke = true
	if not found_smoke:
		push_error("FLIGHT_GAME_ARCADE_PERSIST_FAILED")
		get_tree().quit(18)
		return
	game.reset_hall()
	if game.hall.get_entries().size() != 5:
		push_error("FLIGHT_GAME_ARCADE_RESET_FAILED")
		get_tree().quit(19)
		return
	game.set_active(false)
	game_ui.close_all()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(smoke_hof))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(smoke_prof))
	game.hall.configure_paths(GameHall.DEFAULT_HALL_PATH, GameHall.DEFAULT_PROFILE_PATH)
	game.hall.load_all()
	_apply_scenario("LIVRE")
	for i in range(4):
		view = i
		await get_tree().physics_frame
		await get_tree().process_frame
	view = 0
	print("FLIGHT_SMOKE_READY scene=", scene_name)
	print("FLIGHT_EXP00_B_READY cameras=4 rotors=", visuals.rotors.size())
	print("FLIGHT_RC2_FULL_READY")
	print("FLIGHT_OPS_CHALLENGES_READY")
	print("FLIGHT_ACADEMY_SYNC_READY")
	print("FLIGHT_GAME_MODE_READY")
	print("FLIGHT_GAME_ARCADE_READY")
	print("FLIGHT_COPILOT_READY")
	print("FLIGHT_AUDIO_READY")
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
			ops.obstacles = []
			get_node("HomePad").hide()
			for child in get_children():
				if child is MeshInstance3D and child != imported:
					child.hide()
			scene_name = path.get_file() + " (visual; sem colisão)"
		elif arg.begins_with("--audio-out="):
			audio_out_pref = arg.trim_prefix("--audio-out=").strip_edges().to_lower()

	return true

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	layer.add_child(touch_ui)
	layer.add_child(game_ui)
	touch_ui.action_triggered.connect(_on_touch_action)
	game_ui.play_requested.connect(_on_game_play_requested)
	game_ui.resume_requested.connect(_on_game_resume_requested)
	game_ui.avatar_selected.connect(_on_game_avatar_selected)
	game_ui.player_name_changed.connect(_on_game_player_name_changed)
	game_ui.time_limit_selected.connect(_on_game_time_limit_selected)
	game_ui.wind_profile_selected.connect(_on_game_wind_profile_selected)
	game_ui.gust_mode_selected.connect(_on_game_gust_mode_selected)
	game_ui.hall_reset_requested.connect(_on_game_hall_reset)
	game_ui.menu_toggled.connect(_on_game_menu_toggled)
	game_ui.hall_toggled.connect(_on_game_hall_toggled)
	game_ui.exit_game_requested.connect(_exit_game_mode)

func _apply_avatar_visuals() -> void:
	if game.active:
		var av := GameAvatars.get_by_id(game.avatar_id)
		visuals.set_drone_theme(av["shell"], av["accent"], true)
	else:
		visuals.set_drone_theme(Color("c5cbd0"), Color("38bdf8"), false)

func _enter_game_mode(open_hall: bool = false) -> void:
	local_game_mode = true
	armed = false
	airborne = false
	flight_pause = false
	rth_active = false
	rth_phase = "IDLE"
	velocity = Vector3.ZERO
	_apply_scenario("INSPECAO_FOTO")
	view = 0
	last_view = -1
	game.set_active(true)
	_apply_avatar_visuals()
	if open_hall:
		game_ui.open_hall()
	else:
		game_ui.close_hall()
	sfx.play_event("ui_select")

func _exit_game_mode() -> void:
	local_game_mode = false
	game.set_active(false)
	game_ui.close_all()
	_apply_avatar_visuals()
	_apply_scenario("LIVRE")
	sfx.play_event("ui_select")

func _start_game_run(limit_s: float = -1.0) -> void:
	armed = false
	airborne = false
	flight_pause = false
	rth_active = false
	rth_phase = "IDLE"
	velocity = Vector3.ZERO
	drone.position = spawn
	home_pos = spawn
	heading = 0.0
	drone.rotation.y = 0.0
	view = 0
	last_view = -1
	visuals.set_home_marker(home_pos)
	ops.reset_session()
	ops.configure_wind(game.wind_profile, game.gust_mode)
	ops.gnss_enabled = true
	ops.apas_enabled = true
	_flight_trail.clear()
	ops.mission_goal = "GAME: Passe pelos 5 anéis, faça até 4 fotos (K) e pouse no Home Pad!"
	game_ui.close_hall()
	game.start_run(limit_s)
	_apply_avatar_visuals()
	sfx.play_event("game_start")
	_toast("MODO GAME • %s PRONTO PARA DECOLAR!" % game.player_name)

func _on_game_play_requested(limit_s: float) -> void:
	_start_game_run(limit_s)

func _on_game_resume_requested() -> void:
	if game.active and game.phase == "LOBBY":
		game.phase = "PLAYING"
		game_ui.close_hall()
		sfx.play_event("ui_select")

func _on_game_avatar_selected(av_id: String) -> void:
	game.select_avatar(av_id)
	_apply_avatar_visuals()
	sfx.play_event("ui_select")

func _on_game_player_name_changed(new_name: String) -> void:
	game.set_player_name(new_name)

func _on_game_time_limit_selected(limit_s: float) -> void:
	game.set_time_limit(limit_s)
	sfx.play_event("ui_select")

func _on_game_wind_profile_selected(profile: String) -> void:
	game.set_wind_config(profile, game.gust_mode)
	ops.configure_wind(game.wind_profile, game.gust_mode)
	sfx.play_event("ui_select")

func _on_game_gust_mode_selected(g_mode: int) -> void:
	game.set_wind_config(game.wind_profile, g_mode)
	ops.configure_wind(game.wind_profile, game.gust_mode)
	sfx.play_event("ui_select")

func _on_game_hall_reset() -> void:
	game.reset_hall()
	sfx.play_event("ui_select")
	_toast("HALL DE PONTUAÇÃO RESTAURADO")

func _on_game_menu_toggled() -> void:
	if not game.active:
		_enter_game_mode(false)
		return
	if game_ui.showing_hall:
		game_ui.close_hall()
		return
	if game.phase == "PLAYING":
		game.open_lobby()
	elif game.phase == "LOBBY" and game.started and not game.finished:
		game.phase = "PLAYING"
	elif game.phase == "RESULTS":
		game.open_lobby()
	sfx.play_event("ui_select")

func _on_game_hall_toggled() -> void:
	if game_ui.showing_hall:
		game_ui.close_hall()
		sfx.play_event("ui_select")
		return
	if not game.active:
		_enter_game_mode(true)
	else:
		game_ui.open_hall()
		sfx.play_event("ui_select")

func _on_touch_action(action_name: String) -> void:
	match action_name:
		"toggle_game_mode":
			_on_game_menu_toggled()
		"next_scenario":
			var idx := OpsSystems.SCENARIO_ORDER.find(ops.scenario)
			_apply_scenario(OpsSystems.SCENARIO_ORDER[(idx + 1) % OpsSystems.SCENARIO_ORDER.size()])
		"cycle_wind":
			var w_idx := OpsSystems.WIND_PROFILES.find(ops.wind_profile)
			var nxt_prof: String = OpsSystems.WIND_PROFILES[(w_idx + 1) % OpsSystems.WIND_PROFILES.size()]
			ops.configure_wind(nxt_prof)
			if game.active:
				game.set_wind_config(ops.wind_profile, ops.gust_mode)
			_toast("VENTO: %s" % ops.get_wind_profile_label())
		"toggle_gnss":
			ops.gnss_enabled = not ops.gnss_enabled
			_toast("GNSS ATIVO" if ops.gnss_enabled else "MODO ATTI (SEM GNSS)")
		"toggle_apas":
			ops.apas_enabled = not ops.apas_enabled
			_toast("SENSORES APAS ON" if ops.apas_enabled else "SENSORES APAS OFF")
		_:
			_execute_action(action_name)

func _toast(msg: String) -> void:
	status_toast = msg
	status_toast_timer = 2.6

func _toggle_arm() -> void:
	if ops.battery_empty:
		_toast("BATERIA 0% — REINICIE (R)")
		return
	if armed:
		if not airborne:
			armed = false
			rth_active = false
			rth_phase = "IDLE"
			flight_pause = false
			sfx.play_event("disarm")
			_toast("MOTORES DESARMADOS")
		else:
			_toast("POUSE ANTES DE DESARMAR")
	elif (source == "TECLADO" or rc.fresh()) and _input_axes().length() < 0.12:
		armed = true
		flight_pause = false
		sfx.play_event("arm")
		_toast("MOTORES ARMADOS")

func _handle_csc_toggle() -> void:
	if armed:
		if not airborne:
			armed = false
			rth_active = false
			rth_phase = "IDLE"
			flight_pause = false
			_toast("CSC: MOTORES DESARMADOS")
	elif source == "RC2" and rc.fresh() and not ops.battery_empty:
		armed = true
		flight_pause = false
		_toast("CSC: MOTORES ARMADOS")

func _toggle_flight_pause() -> void:
	if rth_active:
		rth_active = false
		rth_phase = "IDLE"
	flight_pause = not flight_pause
	_toast("FLIGHT PAUSE ATIVO" if flight_pause else "FLIGHT PAUSE LIBERADO")

func _set_home() -> void:
	home_pos = Vector3(drone.position.x, floor_y, drone.position.z)
	visuals.set_home_marker(home_pos)
	_toast("PONTO HOME ATUALIZADO")

func _start_rth() -> void:
	if not ops.gnss_enabled:
		rth_active = false
		rth_phase = "IDLE"
		_toast("RTH BLOQUEADO: SEM GNSS (ATTI)")
		return
	if not armed or not airborne:
		rth_active = false
		rth_phase = "IDLE"
		_toast("RTH DISPONÍVEL APENAS EM VOO")
		return
	flight_pause = false
	rth_active = true
	ops.smart_rth_countdown = -1.0
	ops.smart_rth_dismissed = true
	var dist := Vector2(home_pos.x - drone.position.x, home_pos.z - drone.position.z).length()
	rth_phase = "DESCEND" if dist <= 2.5 else "CLIMB"
	var max_obs := ops.max_obstacle_height_along_path(drone.position, home_pos)
	if max_obs > 0.5 and rth_altitude_m < max_obs + 1.5:
		_toast("RTH ATIVO — CUIDADO: OBSTÁCULO %.0fm NA ROTA!" % max_obs)
	else:
		_toast("RTH ATIVO -> HOME (%.0fm)" % rth_altitude_m)

func _cancel_rth(reason: String) -> void:
	if rth_active:
		rth_active = false
		rth_phase = "IDLE"
		_toast(reason)

func _save_media_json(file_path: String, meta: Dictionary) -> void:
	var f := FileAccess.open(file_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(meta, "\t") + "\n")
		f.close()

func _capture_photo(dry_run: bool = false) -> void:
	ops.camera_mode = "PHOTO"
	photo_count += 1
	photo_flash = 1.0
	ops.sd_free_gb = maxf(0.0, ops.sd_free_gb - 0.012)
	sfx.play_event("photo")
	var g_bonus := game.on_photo() if game.active else 0
	if g_bonus > 0:
		_toast("FOTO #%d (+%d PTS GAME!)" % [photo_count, g_bonus])
	else:
		_toast("FOTO #%d CAPTURADA" % photo_count)
	if dry_run or DisplayServer.get_name() == "headless":
		return
	var pic_dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join("SIS-SIMULATOR")
	DirAccess.make_dir_recursive_absolute(pic_dir)
	var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	var base := pic_dir.path_join("rc2_%s_%03d" % [stamp, photo_count])
	var tex := get_viewport().get_texture()
	if tex != null:
		var img := tex.get_image()
		if img != null:
			img.save_png(base + ".png")
	_save_media_json(base + ".json", {
		"type": "photo",
		"index": photo_count,
		"scenario": ops.scenario,
		"alt_m": snappedf(drone.position.y - floor_y, 0.1),
		"pos": [snappedf(drone.position.x, 0.1), snappedf(drone.position.z, 0.1)],
		"heading_deg": roundi(fposmod(rad_to_deg(-heading), 360.0)),
		"gimbal_deg": snappedf(gimbal_deg, 0.1),
		"zoom_factor": snappedf(zoom_factor, 0.1),
		"wind_ms": snappedf(ops.wind_speed_ms, 0.1),
		"battery_pct": snappedf(ops.battery_pct, 0.1),
	})

func _toggle_record(dry_run: bool = false) -> void:
	ops.camera_mode = "VIDEO"
	recording = not recording
	if recording:
		record_elapsed = 0.0
		sfx.play_event("rec_start")
		_toast("GRAVAÇÃO INICIADA (REC)")
	else:
		ops.clips_count += 1
		ops.total_rec_s += record_elapsed
		sfx.play_event("rec_stop")
		_toast("FILMAGEM SALVA (%.1fs)" % record_elapsed)
		if not dry_run and DisplayServer.get_name() != "headless":
			var pic_dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join("SIS-SIMULATOR")
			DirAccess.make_dir_recursive_absolute(pic_dir)
			var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
			_save_media_json(pic_dir.path_join("clip_%s_%03d.json" % [stamp, ops.clips_count]), {
				"type": "video",
				"clip_index": ops.clips_count,
				"duration_s": snappedf(record_elapsed, 0.1),
				"scenario": ops.scenario,
				"battery_pct": snappedf(ops.battery_pct, 0.1),
			})

func _reset_drone() -> void:
	armed = false
	airborne = false
	flight_pause = false
	rth_active = false
	rth_phase = "IDLE"
	velocity = Vector3.ZERO
	drone.position = spawn
	home_pos = spawn
	visuals.set_home_marker(home_pos)
	heading = 0.0
	last_view = -1
	ops.reset_session()
	_flight_trail.clear()
	if game.active:
		game.start_run()
	_toast("DRONE REINICIADO NO HOME PAD")

func _apply_scenario(scen_name: String) -> void:
	var cfg := ops.apply_scenario(scen_name, floor_y)
	_flight_trail.clear()
	velocity = Vector3.ZERO
	flight_pause = false
	rth_active = false
	rth_phase = "IDLE"
	drone.position = cfg.get("pos", spawn)
	heading = float(cfg.get("heading", 0.0))
	drone.rotation.y = heading
	view = int(cfg.get("view", 0))
	last_view = -1
	home_pos = spawn
	visuals.set_home_marker(home_pos)
	airborne = drone.position.y > floor_y + 0.01
	var wants_armed := bool(cfg.get("armed", false))
	if wants_armed and (source == "TECLADO" or rc.fresh()):
		armed = true
	else:
		armed = false
	_toast(str(cfg.get("toast", scen_name)))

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
		"set_home":
			_set_home()
		"take_photo":
			_capture_photo(dry_run)
		"toggle_record":
			_toggle_record(dry_run)
		"toggle_photo_interval":
			var intervals := [0, 2, 5]
			var idx := intervals.find(ops.photo_interval_s)
			ops.photo_interval_s = intervals[(idx + 1) % intervals.size()]
			ops.interval_accum = 0.0
			_toast("FOTO: ÚNICA" if ops.photo_interval_s == 0 else "INTERVALO FOTO: %ds" % ops.photo_interval_s)
		"toggle_camera_mode":
			ops.camera_mode = "VIDEO" if ops.camera_mode == "PHOTO" else "PHOTO"
			_toast("CÂMERA: " + ("VÍDEO" if ops.camera_mode == "VIDEO" else "FOTO"))
		"cycle_mode":
			mode = (mode + 1) % 3
			_toast("MODO " + mode_names[mode])
		"zoom_reset":
			zoom_factor = 1.0
			_toast("ZOOM 1.0x")
		"toggle_sound":
			_toast("SOM MUDO" if sfx.toggle_mute() else "SOM ATIVADO")
		"cycle_audio_out":
			var out_lbl := sfx.cycle_output_device()
			_toast("SAÍDA DE ÁUDIO: " + out_lbl)

func _sync_bridge_rc2() -> void:
	if not rc.bridge_online or rc.rc2.is_empty():
		return
	var rc2: Dictionary = rc.rc2
	rth_altitude_m = clampf(float(rc2.get("rth_altitude_m", rth_altitude_m)), 5.0, 120.0)
	c1_action = str(rc2.get("c1_action", c1_action))
	c2_action = str(rc2.get("c2_action", c2_action))
	stick_mode = str(rc2.get("stick_mode", stick_mode))
	dial_trigger_mode = str(rc2.get("dial_trigger_mode", dial_trigger_mode))
	focus_locked = bool(rc2.get("focus_locked", focus_locked))
	csc_progress = float(rc2.get("csc_progress", 0.0))

	var seq_keys := [
		"flight_mode_seq", "flight_pause_seq", "rth_seq", "record_seq", "photo_seq",
		"gimbal_preset_seq", "camera_seq", "hud_seq", "zoom_reset_seq", "arm_seq",
		"reset_seq", "csc_seq", "set_home_seq", "camera_mode_seq", "photo_interval_seq",
		"scenario_seq", "wind_seq", "gnss_seq", "apas_seq", "failsafe_seq",
		"signal_loss_seq", "battery_seq",
	]

	if not _seqs_initialized:
		for k in seq_keys:
			_seen_seqs[k] = int(rc2.get(k, 0))
		var init_mode := mode_names.find(str(rc2.get("flight_mode", "NORMAL")))
		if init_mode >= 0:
			mode = init_mode
		recording = bool(rc2.get("recording", false))
		photo_count = int(rc2.get("photo_count", 0))
		ops.wind_level = clampi(int(rc2.get("wind_level", 0)), 0, 3)
		ops.wind_dir_deg = float(rc2.get("wind_dir_deg", 45.0))
		ops.gnss_enabled = bool(rc2.get("gnss_enabled", true))
		ops.apas_enabled = bool(rc2.get("apas_enabled", true))
		ops.failsafe_action = str(rc2.get("failsafe_action", "RTH"))
		ops.photo_interval_s = int(rc2.get("photo_interval_s", 0))
		ops.camera_mode = str(rc2.get("camera_mode", "PHOTO"))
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

	if int(rc2.get("set_home_seq", 0)) != int(_seen_seqs.get("set_home_seq", 0)):
		_seen_seqs["set_home_seq"] = int(rc2.get("set_home_seq", 0))
		_set_home()

	if int(rc2.get("record_seq", 0)) != int(_seen_seqs.get("record_seq", 0)):
		_seen_seqs["record_seq"] = int(rc2.get("record_seq", 0))
		if bool(rc2.get("recording", false)) != recording:
			_toggle_record(false)

	if int(rc2.get("photo_seq", 0)) != int(_seen_seqs.get("photo_seq", 0)):
		_seen_seqs["photo_seq"] = int(rc2.get("photo_seq", 0))
		_capture_photo(false)

	if int(rc2.get("camera_mode_seq", 0)) != int(_seen_seqs.get("camera_mode_seq", 0)):
		_seen_seqs["camera_mode_seq"] = int(rc2.get("camera_mode_seq", 0))
		ops.camera_mode = str(rc2.get("camera_mode", "PHOTO"))
		_toast("CÂMERA: " + ("VÍDEO" if ops.camera_mode == "VIDEO" else "FOTO"))

	if int(rc2.get("photo_interval_seq", 0)) != int(_seen_seqs.get("photo_interval_seq", 0)):
		_seen_seqs["photo_interval_seq"] = int(rc2.get("photo_interval_seq", 0))
		ops.photo_interval_s = int(rc2.get("photo_interval_s", 0))
		ops.interval_accum = 0.0
		_toast("FOTO: ÚNICA" if ops.photo_interval_s == 0 else "INTERVALO FOTO: %ds" % ops.photo_interval_s)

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

	if int(rc2.get("scenario_seq", 0)) != int(_seen_seqs.get("scenario_seq", 0)):
		_seen_seqs["scenario_seq"] = int(rc2.get("scenario_seq", 0))
		_apply_scenario(str(rc2.get("scenario", "LIVRE")))

	if int(rc2.get("wind_seq", 0)) != int(_seen_seqs.get("wind_seq", 0)):
		_seen_seqs["wind_seq"] = int(rc2.get("wind_seq", 0))
		var wl := clampi(int(rc2.get("wind_level", 0)), 0, 3)
		ops.wind_dir_deg = float(rc2.get("wind_dir_deg", 45.0))
		ops.configure_wind(OpsSystems.WIND_PROFILES[wl])
		_toast("VENTO: %s (%.0f m/s)" % [OpsSystems.WIND_LABELS[ops.wind_level], OpsSystems.WIND_SPEEDS[ops.wind_level]])

	if int(rc2.get("gnss_seq", 0)) != int(_seen_seqs.get("gnss_seq", 0)):
		_seen_seqs["gnss_seq"] = int(rc2.get("gnss_seq", 0))
		ops.gnss_enabled = bool(rc2.get("gnss_enabled", true))
		_toast("GNSS ATIVO" if ops.gnss_enabled else "FALHA GNSS — MODO ATTI!")

	if int(rc2.get("apas_seq", 0)) != int(_seen_seqs.get("apas_seq", 0)):
		_seen_seqs["apas_seq"] = int(rc2.get("apas_seq", 0))
		ops.apas_enabled = bool(rc2.get("apas_enabled", true))
		_toast("APAS ON" if ops.apas_enabled else "APAS OFF")

	if int(rc2.get("failsafe_seq", 0)) != int(_seen_seqs.get("failsafe_seq", 0)):
		_seen_seqs["failsafe_seq"] = int(rc2.get("failsafe_seq", 0))
		ops.failsafe_action = str(rc2.get("failsafe_action", "RTH"))
		_toast("FAILSAFE: " + ops.failsafe_action)

	if int(rc2.get("signal_loss_seq", 0)) != int(_seen_seqs.get("signal_loss_seq", 0)):
		_seen_seqs["signal_loss_seq"] = int(rc2.get("signal_loss_seq", 0))
		ops.signal_loss_timer = 6.0
		_toast("SIMULAÇÃO: PERDA DE SINAL O4!")

	if int(rc2.get("battery_seq", 0)) != int(_seen_seqs.get("battery_seq", 0)):
		_seen_seqs["battery_seq"] = int(rc2.get("battery_seq", 0))
		if rc2.get("battery_override_pct") != null:
			ops.set_battery(float(rc2.get("battery_override_pct", 100.0)))
			_toast("BATERIA AJUSTADA: %.0f%%" % ops.battery_pct)

func _apply_academy_state(st: Dictionary, trigger_scenario: bool = true) -> void:
	academy_mode = str(st.get("operation_mode", ""))
	academy_mode_label = str(st.get("operation_mode_label", "LOCAL"))
	academy_mission_title = str(st.get("mission_title", ""))
	academy_course = str(st.get("course_title", ""))
	academy_student = str(st.get("student_alias", ""))
	if not academy_student.is_empty():
		game.apply_academy_student(academy_student)
	local_game_mode = false
	if academy_mode == "game":
		game.set_active(true, float(st.get("game_time_limit_s", 120.0)))
	else:
		game.set_active(false)
		game_ui.close_all()
	_apply_avatar_visuals()
	if trigger_scenario:
		var scen: String = str(st.get("scenario", ""))
		if scen in OpsSystems.SCENARIO_ORDER:
			_apply_scenario(scen)
			var goal_txt: String = str(st.get("mission_goal", ""))
			if not goal_txt.is_empty():
				ops.mission_goal = goal_txt
			_toast("ACADEMY [%s] • %s" % [academy_mode_label, academy_mission_title])

func _apply_copilot_cmd(cmd: Dictionary) -> void:
	var kind: String = str(cmd.get("kind", ""))
	match kind:
		"callout":
			copilot_callout = str(cmd.get("message", ""))
			copilot_callout_timer = 8.0
			sfx.play_event("copilot_radio")
			_toast("CO-PILOT: " + copilot_callout)
		"wind":
			ops.wind_level = clampi(int(cmd.get("value", 0)), 0, OpsSystems.WIND_SPEEDS.size() - 1)
			sfx.play_event("copilot_radio")
			_toast("CO-PILOT VENTO: %s (%.0f m/s)" % [OpsSystems.WIND_LABELS[ops.wind_level], OpsSystems.WIND_SPEEDS[ops.wind_level]])
		"gnss":
			ops.gnss_enabled = not ops.gnss_enabled
			sfx.play_event("copilot_radio")
			_toast("CO-PILOT: " + ("GNSS ATIVO" if ops.gnss_enabled else "FALHA GNSS — ATTI!"))
		"signal_loss":
			ops.signal_loss_timer = 6.0
			sfx.play_event("copilot_radio")
			_toast("CO-PILOT: PERDA DE SINAL O4!")
		"battery":
			ops.set_battery(float(cmd.get("value", 100.0)))
			sfx.play_event("copilot_radio")
			_toast("CO-PILOT BATERIA: %.0f%%" % ops.battery_pct)
		"rth":
			sfx.play_event("copilot_radio")
			_execute_action("toggle_rth")
		"pause":
			sfx.play_event("copilot_radio")
			_execute_action("flight_pause")
		"reset_drone":
			sfx.play_event("copilot_radio")
			_reset_drone()

func _sync_academy() -> void:
	academy_online = academy.online
	if not academy_online or academy.state.is_empty():
		return
	if academy.command_seq != _last_academy_seq:
		var first_sync := (_last_academy_seq == -1)
		_last_academy_seq = academy.command_seq
		if first_sync and local_game_mode:
			academy_mode = str(academy.state.get("operation_mode", ""))
			academy_mode_label = str(academy.state.get("operation_mode_label", "LOCAL"))
			academy_mission_title = str(academy.state.get("mission_title", ""))
			academy_course = str(academy.state.get("course_title", ""))
			academy_student = str(academy.state.get("student_alias", ""))
			if not academy_student.is_empty():
				game.apply_academy_student(academy_student)
		else:
			var should_apply := (not first_sync) or (str(academy.state.get("operation_mode", "")) == "demo") or (academy.command_seq > 0) or (str(academy.state.get("scenario", "LIVRE")) != "LIVRE")
			_apply_academy_state(academy.state, should_apply)
	if academy.copilot_seq != _last_copilot_seq:
		var first_cp := (_last_copilot_seq == -1)
		_last_copilot_seq = academy.copilot_seq
		if not first_cp and academy.copilot_seq > 0:
			_apply_copilot_cmd(academy.copilot_cmd)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if game_ui.is_text_editing():
		if event.physical_keycode == KEY_ESCAPE:
			game_ui.blur_text_input()
		return
	if game_ui.is_modal_open():
		match event.physical_keycode:
			KEY_ENTER, KEY_KP_ENTER:
				game_ui.trigger_primary_action()
			KEY_F4:
				_on_game_menu_toggled()
			KEY_F5:
				_on_game_hall_toggled()
			KEY_ESCAPE:
				game_ui.handle_escape()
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
		KEY_C: _execute_action("cycle_camera")
		KEY_F1: hud.details = not hud.details
		KEY_F2: _execute_action(c1_action)
		KEY_F3: _execute_action(c2_action)
		KEY_F4: _on_game_menu_toggled()
		KEY_F5: _on_game_hall_toggled()
		KEY_M: _execute_action("cycle_mode")
		KEY_P: _execute_action("flight_pause")
		KEY_H: _execute_action("toggle_rth")
		KEY_U: _execute_action("set_home")
		KEY_G: _execute_action("gimbal_recenter_90")
		KEY_F:
			focus_locked = not focus_locked
			_toast("FOCO AF TRAVADO" if focus_locked else "FOCO AF LIVRE")
		KEY_K: _execute_action("take_photo")
		KEY_V: _execute_action("toggle_record")
		KEY_I: _execute_action("toggle_photo_interval")
		KEY_N: _on_touch_action("next_scenario")
		KEY_B: _on_touch_action("cycle_wind")
		KEY_T: _on_touch_action("toggle_gnss")
		KEY_O: _on_touch_action("toggle_apas")
		KEY_X:
			ops.signal_loss_timer = 6.0
			_toast("SIMULAÇÃO: PERDA DE SINAL O4!")
		KEY_L: _execute_action("toggle_sound")
		KEY_F6: _execute_action("cycle_audio_out")
		KEY_R: _reset_drone()
		KEY_ESCAPE:
			if game.active:
				_on_game_menu_toggled()
			else:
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
	var to_home := Vector2(home_pos.x - drone.position.x, home_pos.z - drone.position.z)
	var dist := to_home.length()
	var current_alt := drone.position.y - floor_y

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
			var desired_heading := atan2(-dir2.x, -dir2.y)
			heading = lerp_angle(heading, desired_heading, minf(dt * 2.5, 1.0))
			drone.rotation.y = heading
			var horiz_speed := minf(dist * 1.4, 8.0)
			var alt_err := rth_altitude_m - current_alt
			return Vector3(dir2.x * horiz_speed, clampf(alt_err * 1.2, -2.0, 2.5), dir2.y * horiz_speed)

	var center_vel := Vector2.ZERO
	if dist > 0.08:
		center_vel = to_home.limit_length(1.5) * 1.6
	if drone.position.y <= floor_y + 0.04 and velocity.y <= 0.1:
		armed = false
		rth_active = false
		rth_phase = "IDLE"
		_toast("RTH CONCLUÍDO NO HOME")
		return Vector3.ZERO
	return Vector3(center_vel.x, -2.2, center_vel.y)

func _physics_process(dt: float) -> void:
	_sync_bridge_rc2()
	_sync_academy()

	var modal_open := game_ui.is_modal_open()

	if status_toast_timer > 0.0:
		status_toast_timer = maxf(0.0, status_toast_timer - dt)
		if status_toast_timer == 0.0:
			status_toast = ""
	if copilot_callout_timer > 0.0:
		copilot_callout_timer = maxf(0.0, copilot_callout_timer - dt)
		if copilot_callout_timer == 0.0:
			copilot_callout = ""
	photo_flash = maxf(0.0, photo_flash - dt * 3.5)

	var dist_home := Vector2(drone.position.x - home_pos.x, drone.position.z - home_pos.z).length()
	var alt_now := drone.position.y - floor_y
	var prox := ops.sample_proximity(drone.position, heading)
	var apas_braking := false
	var tree_avoiding := false
	var tree_avoid_name := ""
	var a := Vector4.ZERO

	if not modal_open:
		if recording:
			record_elapsed += dt
			ops.sd_free_gb = maxf(0.0, ops.sd_free_gb - 0.004 * dt)

		ops.step_wind(dt, drone.position)
		visuals.update_windsock(ops.current_wind)

		if airborne:
			ops.flight_time_s += dt
			ops.max_alt_m = maxf(ops.max_alt_m, alt_now)
			ops.max_dist_m = maxf(ops.max_dist_m, dist_home)
			var xz := Vector2(drone.position.x, drone.position.z)
			if _flight_trail.is_empty() or _flight_trail[_flight_trail.size() - 1].distance_to(xz) >= 1.2:
				_flight_trail.append(xz)
				if _flight_trail.size() > 90:
					_flight_trail.remove_at(0)

		var bat_ev := ops.step_battery(dt, armed, airborne, velocity, mode, ops.wind_speed_ms, dist_home)
		if bat_ev == "TRIGGER_SMART_RTH":
			if ops.gnss_enabled:
				_start_rth()
			else:
				_toast("BATERIA BAIXA (SEM GNSS PARA RTH!)")
		elif bat_ev == "CRITICAL_AUTOLAND":
			_cancel_rth("BATERIA CRÍTICA: POUSO AUTOMÁTICO!")
			_toast("BATERIA <= 10%: POUSO CRÍTICO FORÇADO")
		elif bat_ev == "BATTERY_EMPTY":
			armed = false
			rth_active = false
			rth_phase = "IDLE"
			_toast("BATERIA ESGOTADA (0%)!")

		var link_ev := ops.step_link(dt, dist_home)
		if link_ev == "SIGNAL_LOST" and airborne:
			if ops.failsafe_action == "RTH" and ops.gnss_enabled:
				_start_rth()
			elif ops.failsafe_action == "HOVER":
				flight_pause = true
				_toast("SINAL O4 PERDIDO: FAILSAFE HOVER")
			else:
				ops.critical_autoland = true
				_toast("SINAL O4 PERDIDO: FAILSAFE POUSO")

		if (source == "RC2" and not rc.fresh()) or not get_window().has_focus():
			armed = false
			flight_pause = false
			if rth_active:
				_cancel_rth("RTH INTERROMPIDO (FAILSAFE)")

		var raw_sticks := _input_axes()
		if ops.signal_pct <= 0.1:
			raw_sticks = Vector4.ZERO
		if rth_active and raw_sticks.length() > 0.55:
			_cancel_rth("RTH INTERROMPIDO PELO PILOTO")
		if flight_pause and raw_sticks.length() > 0.20:
			flight_pause = false
			_toast("FLIGHT PAUSE LIBERADO")

		if ops.photo_interval_s > 0 and armed and airborne and not recording:
			ops.interval_accum += dt
			if ops.interval_accum >= float(ops.photo_interval_s):
				ops.interval_accum = 0.0
				_capture_photo(false)

		var dial_l: float = float(rc.dials.x) if (source == "RC2" and rc.fresh()) else 0.0
		var dial_r: float = float(rc.dials.y) if (source == "RC2" and rc.fresh()) else 0.0
		if dial_trigger_mode == "flick":
			if absf(dial_l) >= 0.78:
				_dial_l_extreme_t += dt
				if _dial_l_extreme_t < 0.20:
					dial_l = 0.0
			else:
				_dial_l_extreme_t = 0.0
			if absf(dial_r) >= 0.78:
				_dial_r_extreme_t += dt
				if _dial_r_extreme_t < 0.20:
					dial_r = 0.0
			else:
				_dial_r_extreme_t = 0.0
		else:
			_dial_l_extreme_t = 0.0
			_dial_r_extreme_t = 0.0
		var key_gimbal := float(Input.is_physical_key_pressed(KEY_BRACKETRIGHT)) - float(Input.is_physical_key_pressed(KEY_BRACKETLEFT))
		var key_zoom := float(Input.is_physical_key_pressed(KEY_EQUAL)) - float(Input.is_physical_key_pressed(KEY_MINUS))
		var gimbal_rate: float = (dial_l if absf(dial_l) > 0.06 else 0.0) + key_gimbal
		var zoom_rate: float = (dial_r if absf(dial_r) > 0.06 else 0.0) + key_zoom
		if gimbal_rate != 0.0:
			gimbal_deg = clampf(gimbal_deg + gimbal_rate * 65.0 * dt, GIMBAL_MIN, GIMBAL_MAX)
		visuals.set_gimbal_pitch(gimbal_deg)
		if zoom_rate != 0.0:
			zoom_factor = clampf(zoom_factor + zoom_rate * 1.8 * dt, ZOOM_MIN, ZOOM_MAX)

		prox = ops.sample_proximity(drone.position, heading)
		if bool(prox.get("collided", false)) and (armed or airborne):
			ops.collisions += 1
			sfx.play_event("collision")
			if game.active:
				game.on_collision()
			armed = false
			rth_active = false
			rth_phase = "IDLE"
			flight_pause = false
			velocity = Vector3(0.0, -1.5, 0.0)
			_toast("COLISÃO COM %s! (R p/ reiniciar)" % str(prox.get("collision_name", "OBSTÁCULO")))

		if game.active:
			var gev := game.step(dt, drone.position, airborne)
			var g_event: String = str(gev.get("event", ""))
			if g_event == "START":
				sfx.play_event("game_start")
			elif g_event == "TICK":
				sfx.play_event("countdown_tick")
			elif g_event == "CHECKPOINT":
				sfx.play_event("checkpoint")
				var gained_pts := int(gev.get("points", 150))
				var st_val := int(gev.get("streak", 1))
				var st_tag := " • STREAK x%d!" % st_val if st_val >= 2 else ""
				var suffix := "POUSE NO HOME PAD!" if bool(gev.get("all_done", false)) else "SIGA PARA O PRÓXIMO ANEL"
				_toast("CHECKPOINT %d/%d (+%d PTS%s) • %s" % [int(gev.get("cp", 0)), int(gev.get("total", 5)), gained_pts, st_tag, suffix])
			elif g_event == "TIMEOUT":
				var is_rec := bool(gev.get("is_new_record", false))
				sfx.play_event("new_record" if is_rec else "timeout")
				if airborne:
					flight_pause = true
				_toast("TEMPO ESGOTADO! MEDALHA %s • %d PTS" % [game.medal, game.score])

		last_input = raw_sticks if armed else Vector4.ZERO
		a = Vector4(_dead(last_input.x), _dead(last_input.y), _dead(last_input.z), _dead(last_input.w))
		var target := Vector3.ZERO
		var accel := 5.0

		if ops.battery_empty:
			target = Vector3(0.0, -6.0, 0.0)
			accel = 9.0
		elif armed and ops.critical_autoland:
			heading -= a.w * 1.2 * dt
			drone.rotation.y = heading
			var p_crit: Vector3 = Vector3(a.x, 0, -a.y).limit_length() * 3.0
			p_crit = p_crit.rotated(Vector3.UP, heading)
			target = Vector3(p_crit.x, -1.6, p_crit.z)
		elif armed and rth_active:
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
			if ops.gnss_enabled:
				if ops.wind_speed_ms > 0.5:
					target += ops.current_wind * 0.14
			else:
				accel = 1.6
				target += ops.current_wind * 0.65
			if not airborne and a.z <= 0.0:
				target = Vector3.ZERO

		if armed and not ops.battery_empty:
			var apas_res := ops.apply_apas_brake(drone.position, target, mode)
			target = apas_res.get("vel", target)
			apas_braking = bool(apas_res.get("braking", false))
			var tree_res := ops.apply_tree_avoidance(drone.position, target, mode)
			target = tree_res.get("vel", target)
			tree_avoiding = bool(tree_res.get("avoiding", false))
			tree_avoid_name = str(tree_res.get("tree_name", ""))

		var was_airborne := airborne
		var prev_vel_y := velocity.y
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

		if was_airborne and not airborne:
			var summary := ops.build_debrief(dist_home, absf(prev_vel_y))
			if game.active:
				var g_summary := game.on_landing(dist_home, absf(prev_vel_y))
				if not g_summary.is_empty():
					summary = g_summary
					ops.debrief_text = g_summary
					armed = false
					rth_active = false
					rth_phase = "IDLE"
					var is_new_rec := bool(game.last_record_result.get("is_new_record", false))
					sfx.play_event("new_record" if is_new_rec else "medal")
			elif academy_mode == "course":
				summary = "CURSO • %s • Fotos: %d" % [summary, photo_count]
				ops.debrief_text = summary
			_toast(summary)
			if ops.critical_autoland:
				armed = false
				ops.critical_autoland = false
	else:
		last_input = Vector4.ZERO

	var tilt_x := 0.0 if (modal_open or flight_pause or rth_active) else a.x
	var tilt_y := 0.0 if (modal_open or flight_pause or rth_active) else a.y
	body.rotation.z = lerpf(body.rotation.z, -tilt_x * 0.22, minf(dt * 5, 1))
	body.rotation.x = lerpf(body.rotation.x, -tilt_y * 0.22, minf(dt * 5, 1))
	visuals.animate_rotors(dt, (armed or airborne) and not modal_open)
	_update_camera(dt)

	var views := ["EXTERNA", "FPV", "VLOS", "ORBITAL"]
	var age := "—" if rc.last_fresh < 0 else "%d ms" % (Time.get_ticks_msec() - rc.last_fresh)
	var max_obs_rth := ops.max_obstacle_height_along_path(drone.position, home_pos)
	var g_snap: Dictionary = game.get_snapshot(drone.position, home_pos)
	if game.active:
		var t_world: Vector3 = g_snap.get("target_world_pos", home_pos)
		g_snap["target_in_front"] = not camera.is_position_behind(t_world)
		g_snap["target_screen_pos"] = camera.unproject_position(t_world)
		if int(g_snap.get("next_cp", 0)) >= int(g_snap.get("total_cp", 5)):
			g_snap["target_label"] = "HOME PAD · %.0fm" % float(g_snap.get("next_cp_dist", 0.0))
		else:
			g_snap["target_label"] = "ANEL %d · %.0fm" % [int(g_snap.get("next_cp", 0)) + 1, float(g_snap.get("next_cp_dist", 0.0))]

	modal_open = game_ui.is_modal_open()
	var snap := {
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
		"distance": dist_home,
		"heading": fposmod(rad_to_deg(-heading), 360.0),
		"gimbal_deg": gimbal_deg,
		"zoom_factor": zoom_factor,
		"flight_pause": flight_pause,
		"rth_active": rth_active,
		"rth_phase": rth_phase,
		"rth_altitude_m": rth_altitude_m,
		"rth_low_warning": max_obs_rth > 0.5 and rth_altitude_m < max_obs_rth + 1.5,
		"rth_obstacle_h": max_obs_rth,
		"recording": recording,
		"record_elapsed": record_elapsed,
		"focus_locked": focus_locked,
		"photo_count": photo_count,
		"photo_interval_s": ops.photo_interval_s,
		"camera_mode": ops.camera_mode,
		"sd_free_gb": ops.sd_free_gb,
		"clips_count": ops.clips_count,
		"photo_flash": photo_flash,
		"toast": status_toast,
		"copilot_callout": copilot_callout,
		"sound_muted": sfx.muted,
		"audio_output": sfx.output_device_label,
		"stick_mode": stick_mode,
		"dial_trigger_mode": dial_trigger_mode,
		"c1_action": c1_action,
		"c2_action": c2_action,
		"csc_progress": csc_progress,
		"battery_pct": ops.battery_pct,
		"voltage": ops.voltage,
		"rth_reserve_pct": ops.rth_reserve_pct,
		"smart_rth_countdown": ops.smart_rth_countdown,
		"critical_autoland": ops.critical_autoland,
		"wind_level": ops.wind_level,
		"wind_label": ops.get_wind_profile_label(),
		"wind_profile": ops.get_wind_profile_label(),
		"wind_speed_ms": ops.wind_speed_ms,
		"wind_dir_deg": ops.wind_dir_deg,
		"gust_active": ops.gust_active,
		"gust_mode": ops.gust_mode,
		"high_wind_warning": ops.high_wind_warning,
		"gnss_enabled": ops.gnss_enabled,
		"satellites": ops.satellites,
		"signal_pct": ops.signal_pct,
		"apas_enabled": ops.apas_enabled,
		"apas_braking": apas_braking,
		"tree_avoiding": tree_avoiding,
		"tree_avoid_name": tree_avoid_name,
		"prox": prox,
		"obstacles": ops.obstacles,
		"flight_trail": _flight_trail,
		"game_checkpoints": GameMode.CHECKPOINTS,
		"drone_pos_xz": Vector2(drone.position.x, drone.position.z),
		"home_pos_xz": Vector2(home_pos.x, home_pos.z),
		"drone_rel": Vector2(drone.position.x - home_pos.x, drone.position.z - home_pos.z),
		"hud_details": hud.details,
		"scenario": ops.scenario,
		"mission_goal": ops.mission_goal,
		"debrief": ops.debrief_text,
		"collisions": ops.collisions,
		"academy_online": academy_online,
		"academy_mode": academy_mode,
		"academy_mode_label": academy_mode_label,
		"academy_mission_title": academy_mission_title,
		"academy_course": academy_course,
		"academy_student": academy_student,
		"game": g_snap,
		"game_modal_open": modal_open,
	}
	sfx.update_flight((armed or airborne) and not modal_open, airborne, velocity.length(), ops.wind_speed_ms, mode, velocity.y, camera.position.distance_to(drone.position))
	sfx.update_alerts(dt, rth_active, ops.smart_rth_countdown > 0.0, ops.critical_autoland or ops.signal_pct <= 0.5)
	academy.send_telemetry(dt, {
		"pos_x": drone.position.x,
		"pos_z": drone.position.z,
		"alt_m": drone.position.y - floor_y,
		"home_x": home_pos.x,
		"home_z": home_pos.z,
		"speed_ms": velocity.length(),
		"dist_home_m": dist_home,
		"heading_deg": fposmod(rad_to_deg(-heading), 360.0),
		"battery_pct": ops.battery_pct,
		"voltage": ops.voltage,
		"satellites": ops.satellites,
		"signal_pct": ops.signal_pct,
		"wind_level": ops.wind_level,
		"wind_speed_ms": ops.wind_speed_ms,
		"wind_dir_deg": ops.wind_dir_deg,
		"gimbal_deg": gimbal_deg,
		"zoom_factor": zoom_factor,
		"photo_count": photo_count,
		"clips_count": ops.clips_count,
		"collisions": ops.collisions,
		"armed": armed,
		"airborne": airborne,
		"gnss_enabled": ops.gnss_enabled,
		"apas_enabled": ops.apas_enabled,
		"apas_braking": apas_braking,
		"recording": recording,
		"rth_active": rth_active,
		"flight_pause": flight_pause,
		"critical_autoland": ops.critical_autoland,
		"high_wind_warning": ops.high_wind_warning,
		"mode": mode_names[mode],
		"camera": views[view],
		"scenario": ops.scenario,
		"rth_phase": rth_phase,
		"debrief": ops.debrief_text,
		"game": g_snap,
	})
	hud.update_display(snap)
	touch_ui.update_state(snap)
	game_ui.update_state(snap)

func _update_camera(dt: float) -> void:
	var showcase := (game.active and game_ui.is_modal_open() and not airborne)
	body.visible = showcase or view != 1
	var snap := last_view != view
	last_view = view
	var weight := 1.0 if snap else 1.0 - exp(-8.0 * dt)
	if showcase:
		camera.fov = 58
		orbit_angle += dt * 0.45
		var target := drone.position + Vector3(0, 0.75, 2.05).rotated(Vector3.UP, orbit_angle)
		camera.position = camera.position.lerp(target, 1.0 - exp(-5.0 * dt))
		camera.look_at(drone.position + Vector3(0, 0.08, 0))
	elif view == 0:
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
