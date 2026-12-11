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
const WorldLoader = preload("res://world_loader.gd")
const OnboardCamera = preload("res://onboard_camera.gd")
const MissionRuntime = preload("res://mission_runtime.gd")
const OperationEnv = preload("res://operation_env.gd")
const EnvUI = preload("res://env_ui.gd")
const RC2QuickMenu = preload("res://rc2_quick_menu.gd")
const MultiplayerSync = preload("res://multiplayer_sync.gd")

const MAX_ALT := 120.0
const DEAD := 0.07
const GIMBAL_MIN := -90.0
const GIMBAL_MAX := 30.0
const ZOOM_MIN := 1.0
const ZOOM_MAX := 4.0
const WORLD_ORDER := ["LEGACY", "ARENA", "PAMPA", "FARM"]
const WORLD_GAME_EXPERIENCES := {
	"LEGACY": "LEGACY-GAME-001",
	"ARENA": "ARENA-GAME-001",
	"PAMPA": "PAMPA-GAME-001",
	"FARM": "FARM-GAME-001",
}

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
var world_loader: WorldLoader = WorldLoader.new()
var onboard_cam: OnboardCamera = OnboardCamera.new()
var mission_rt: MissionRuntime = MissionRuntime.new()
var op_env: OperationEnv = OperationEnv.new()
var env_ui: EnvUI = EnvUI.new()
var rc2_menu: RC2QuickMenu = RC2QuickMenu.new()
var mp: MultiplayerSync = MultiplayerSync.new()
var _sun: DirectionalLight3D
var _remote_drones_root := Node3D.new()
var _remote_drones: Dictionary = {}

var last_view := -1
var orbit_angle := 0.0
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
var dial_trigger_mode := "flick"
var _dial_l_extreme_t := 0.0
var _dial_r_extreme_t := 0.0
var csc_progress := 0.0
var quick_menu_progress := 0.0
var _rc2_dial_cooldown := 0.0
var _menu_auto_paused := false
var _was_modal_open := false
var _rc2_neutral_seen := false
var _rc2_takeoff_hold_t := 0.0
var _rc2_disarm_hold_t := 0.0
var rc2_arm_progress := 0.0
var rc2_arm_hint := ""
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
var _seen_command_id := ""
var _applied_command_id := ""
var _completed_command_ids: Dictionary = {}
var _deferred_academy_state: Dictionary = {}
var _session_running_sent := false
var _session_result_sent := false
var _last_photo_evidence: Array[Dictionary] = []
var current_world_id := "LEGACY"
var current_experience_id := ""
var current_session_id := ""
var world_targets: Array[Dictionary] = []
var world_plots: Array[Dictionary] = []
var world_no_land_zones: Array[Dictionary] = []
var academy_session_state := "idle"
var copilot_callout := ""
var copilot_callout_timer := 0.0

var local_game_mode := false
var _local_mission_run := false
var audio_out_pref := "hdmi"
var _audio_arg_explicit := false
var _cli_env_overrides: Dictionary = {}
var _startup_world_arg := ""
var _startup_mp_server := ""
var _startup_mp_room := ""
var _startup_mp_host := false
var _window_focused := true
var _focus_override := -1
var _frame_time_ms := 16.6
var _screen_check_accum := 0.0
var _last_screen_count := -1
var _was_failsafe := false
var _flight_trail: Array[Vector2] = []

func _ready() -> void:
	add_child(rc)
	add_child(academy)
	add_child(game)
	add_child(sfx)
	add_child(world_loader)
	add_child(onboard_cam)
	add_child(mission_rt)
	add_child(mp)
	add_child(_remote_drones_root)
	mp.room_joined.connect(_on_mp_room_joined)
	mp.room_left.connect(_on_mp_room_left)
	mp.room_error.connect(_on_mp_room_error)
	mp.peers_updated.connect(_on_mp_peers_updated)
	mp.copilot_received.connect(_apply_copilot_cmd)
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
	_sun = sun
	add_child(drone)
	drone.add_child(body)
	add_child(visuals)
	visuals.build_drone(body)
	visuals.set_gimbal_pitch(gimbal_deg)
	world_loader.configure(e, sun)
	_apply_world("LEGACY")
	add_child(camera)
	camera.current = true
	camera.far = 1200
	camera.fov = 80
	var is_smoke := "--smoke-test" in OS.get_cmdline_user_args()
	if not is_smoke:
		op_env.load_prefs()
	if not _load_args():
		get_tree().quit(2)
		return
	if not is_smoke:
		op_env.apply_cli_overrides(_cli_env_overrides)
		if not _audio_arg_explicit:
			audio_out_pref = op_env.audio_out
		else:
			op_env.audio_out = audio_out_pref
	if not _startup_world_arg.is_empty() and _startup_world_arg != current_world_id:
		_apply_world(_startup_world_arg)
		game.set_world_choice(_startup_world_arg)
	drone.position = spawn
	home_pos = spawn
	_build_hud()
	if is_smoke:
		call_deferred("_smoke_test")
	else:
		var pres := op_env.apply_presentation(_sun, get_viewport())
		if not op_env.is_headless():
			_last_screen_count = DisplayServer.get_screen_count()
		if bool(pres.get("recovered", false)):
			_toast(str(pres.get("reason", "Monitor recuperado para Monitor 1")))
		sfx.configure_output(audio_out_pref)
		sfx.set_music_enabled(op_env.music_enabled)
		if not _startup_mp_server.is_empty():
			mp.server_url = mp.normalize_url(_startup_mp_server)
		if _startup_mp_host:
			call_deferred("_on_mp_create_room", mp.server_url)
		elif not _startup_mp_room.is_empty():
			call_deferred("_on_mp_join_room", mp.server_url, _startup_mp_room)
		if "--game" in OS.get_cmdline_user_args():
			call_deferred("_enter_game_mode", false)

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN:
			_window_focused = true
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_window_focused = false

func _is_window_focused() -> bool:
	if _focus_override == 0:
		return false
	if _focus_override == 1:
		return true
	if op_env.is_headless():
		return _window_focused
	var win := get_window()
	if win != null and win.has_focus():
		return true
	return _window_focused

func _process(delta: float) -> void:
	_frame_time_ms = lerpf(_frame_time_ms, clampf(delta * 1000.0, 0.1, 250.0), 0.15)
	if op_env.is_headless():
		return
	_screen_check_accum += delta
	if _screen_check_accum >= 1.5:
		_screen_check_accum = 0.0
		var cnt := DisplayServer.get_screen_count()
		if cnt != _last_screen_count:
			_last_screen_count = cnt
			var res := op_env.resolve_valid_screen(op_env.screen_index, cnt)
			if bool(res.get("recovered", false)):
				op_env.apply_presentation(_sun, get_viewport())
				_toast(str(res.get("reason", "Monitor desconectado — recuperado para Monitor 1")))

func _smoke_test() -> void:
	if visuals.rotors.size() != 4 or not is_instance_valid(hud) or not is_instance_valid(visuals.gimbal_pivot) or not is_instance_valid(touch_ui) or not is_instance_valid(game_ui):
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
		"experience_id": "LEGACY-GAME-001",
		"mission_title": "Circuito 3D",
		"mission_goal": "Teste Game",
		"game_time_limit_s": 120,
	}, true)
	if not game.active or game.checkpoints.size() != 5:
		push_error("FLIGHT_GAME_MODE_ACTIVE_FAILED")
		get_tree().quit(6)
		return
	# G01: First frame establishes _prev_pos without scoring; lateral, hover, and out-of-order passes fail; plane crossing scores once
	game.step(0.05, Vector3(4.5, 5.0, -9.0), true)
	var lat_ev := game.step(0.05, Vector3(4.5, 5.0, -15.0), true)
	game.reset_run()
	game.step(0.05, Vector3(0.0, 5.0, -10.5), true)
	var hov_ev := game.step(0.05, Vector3(0.0, 5.0, -11.5), true)
	game.reset_run()
	game.step(0.05, Vector3(-7.0, 7.5, -21.0), true)
	var ooo_ev := game.step(0.05, Vector3(-7.0, 7.5, -27.0), true)
	game.reset_run()
	game.step(0.05, Vector3(0.0, 5.0, -9.0), true)
	var cp_ev := game.step(0.05, Vector3(0.0, 5.0, -15.0), true)
	var back_ev := game.step(0.05, Vector3(0.0, 5.0, -9.0), true)
	if str(lat_ev.get("event", "")) == "CHECKPOINT" or str(hov_ev.get("event", "")) == "CHECKPOINT" or str(ooo_ev.get("event", "")) == "CHECKPOINT" or not back_ev.is_empty() or game.next_cp != 1 or game.score != 150 or str(cp_ev.get("event", "")) != "CHECKPOINT":
		push_error("FLIGHT_GAME_MODE_CP_FAILED")
		get_tree().quit(7)
		return
	# G02: Timeout freezes score while preserving aircraft control (armed stays true)
	armed = true
	airborne = true
	var to_ev := game.step(125.0, Vector3(0.0, 5.0, -9.0), true)
	var after_to_ev := game.step(0.05, Vector3(-7.0, 7.5, -20.0), true)
	after_to_ev = game.step(0.05, Vector3(-7.0, 7.5, -28.0), true)
	if str(to_ev.get("event", "")) != "TIMEOUT" or not game.finished or not game.timed_out or game.score != 150 or not after_to_ev.is_empty() or not armed:
		push_error("FLIGHT_GAME_TIMEOUT_FAILED")
		get_tree().quit(7)
		return
	armed = false
	airborne = false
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
	if sfx.output_device_label.is_empty() or hud.details:
		push_error("FLIGHT_AUDIO_HUD_DEFAULT_FAILED")
		get_tree().quit(27)
		return
	# Tree repulsion & random wind checks
	_apply_world("LEGACY")
	var test_tree_pos := Vector3.ZERO
	for obs in ops.obstacles:
		if str(obs.get("kind", "")) == "tree":
			var tc: Vector3 = obs.get("center", Vector3.ZERO)
			test_tree_pos = Vector3(tc.x + 0.5, 2.0, tc.z + 0.2)
			break
	var tree_av := ops.apply_tree_avoidance(test_tree_pos, Vector3.ZERO, 1)
	if not bool(tree_av.get("avoiding", false)) or Vector2(tree_av["vel"].x, tree_av["vel"].z).length() < 0.5:
		push_error("FLIGHT_TREE_AVOIDANCE_FAILED")
		get_tree().quit(28)
		return
	ops.configure_wind("ALEATORIO", 3)
	ops.step_wind(0.5, Vector3(5.0, 10.0, -15.0))
	if not ops.wind_random_enabled or ops.gust_mode != 3:
		push_error("FLIGHT_RANDOM_WIND_FAILED")
		get_tree().quit(29)
		return
	# W03: 20 consecutive world switches in ground state without node leak
	for step_idx in range(20):
		var target_w := "ARENA" if step_idx % 2 == 0 else "LEGACY"
		if not _apply_world(target_w) or world_loader.get_world_child_count() != 1:
			push_error("FLIGHT_WORLD_SWITCH_FAILED")
			get_tree().quit(11)
			return
	_apply_world("LEGACY")
	# W05: Invalid or unimplemented worlds must reject safely keeping previous world
	var bad_planned := world_loader.load_world("CAMPUS")
	var bad_unknown := world_loader.load_world("NO_SUCH_WORLD")
	if bool(bad_planned.get("ok", false)) or bool(bad_unknown.get("ok", false)) or current_world_id != "LEGACY":
		push_error("FLIGHT_WORLD_REJECT_FAILED")
		get_tree().quit(12)
		return
	# W04 + C02: Defer world/mode change while armed/airborne, apply on landing, deduplicate repeat command_id
	armed = true
	airborne = true
	var def_res := _handle_academy_command({"command_id": "cmd-w04", "world_id": "ARENA", "operation_mode": "demo", "operation_mode_label": "DEMONSTRAÇÃO", "scenario": "LIVRE", "mission_title": "Arena"}, true)
	if def_res != "deferred" or current_world_id != "LEGACY" or not armed:
		push_error("FLIGHT_DEFER_FAILED")
		get_tree().quit(13)
		return
	armed = false
	airborne = false
	var pend := _deferred_academy_state.duplicate(true)
	_deferred_academy_state = {}
	var app_res := _handle_academy_command(pend, true)
	var dup_res := _handle_academy_command({"command_id": "cmd-w04", "world_id": "LEGACY", "operation_mode": "local", "scenario": "LIVRE"}, true)
	if app_res != "loaded" or current_world_id != "ARENA" or dup_res != "duplicate":
		push_error("FLIGHT_DEDUP_FAILED")
		get_tree().quit(14)
		return
	_apply_world("LEGACY")
	_apply_scenario("LIVRE")
	# WORLDS-EXP00-B: 3 distinct ARENA game layouts + ARENA course + clearance validation
	var arena_layouts: Array[String] = []
	for spec in [
		{"eid": "ARENA-GAME-001", "mode": "game", "dur": 120, "cps": 5, "wind": 0, "unlim": false},
		{"eid": "ARENA-GAME-002", "mode": "game", "dur": 150, "cps": 7, "wind": 1, "unlim": false},
		{"eid": "ARENA-GAME-003", "mode": "game", "dur": 150, "cps": 5, "wind": 2, "unlim": false},
		{"eid": "ARENA-COURSE-001", "mode": "course", "dur": 0, "cps": 4, "wind": 0, "unlim": true},
	]:
		var cmd_res := _handle_academy_command({
			"command_id": "cmd-" + str(spec["eid"]),
			"world_id": "ARENA",
			"experience_id": str(spec["eid"]),
			"operation_mode": str(spec["mode"]),
			"operation_mode_label": str(spec["mode"]).to_upper(),
			"scenario": "LIVRE",
			"mission_title": str(spec["eid"]),
			"game_time_limit_s": int(spec["dur"]),
		}, true)
		if cmd_res != "loaded" or not game.active or game.checkpoints.size() != int(spec["cps"]) or ops.wind_level != int(spec["wind"]) or game.unlimited_time != bool(spec["unlim"]) or not game.validate_clearance(ops.obstacles):
			push_error("FLIGHT_ARENA_PARAM_FAILED_" + str(spec["eid"]))
			get_tree().quit(15)
			return
		if str(spec["mode"]) == "game":
			arena_layouts.append(str(game.checkpoints))
	if arena_layouts.size() != 3 or arena_layouts[0] == arena_layouts[1] or arena_layouts[0] == arena_layouts[2] or arena_layouts[1] == arena_layouts[2]:
		push_error("FLIGHT_ARENA_DISTINCT_LAYOUTS_FAILED")
		get_tree().quit(16)
		return
	_apply_academy_state({"operation_mode": "local", "operation_mode_label": "LOCAL", "scenario": "LIVRE", "experience_id": ""}, true)
	# WORLDS-EXP00-C: PAMPA world + 17 bovines + no-land pond + OnboardCamera pose/footprint/SHA-256
	if not _apply_world("PAMPA") or world_targets.size() < 17 or world_no_land_zones.size() < 1 or _check_no_land_zone(Vector3(-42.0, 0.25, -54.0)).is_empty():
		push_error("FLIGHT_PAMPA_WORLD_FAILED")
		get_tree().quit(17)
		return
	var found_b017 := false
	for tgt in world_targets:
		if str(tgt.get("id", "")) == "bovine_017":
			found_b017 = true
			break
	if not found_b017:
		push_error("FLIGHT_PAMPA_TARGET_MISSING")
		get_tree().quit(18)
		return
	onboard_cam.sync_pose(Vector3(10.0, 20.25, -30.0), 0.2, -90.0, 2.0)
	var fp_ob := onboard_cam.estimate_ground_footprint(20.0, -90.0, 40.0, Vector3(10.0, 20.25, -30.0), 0.2, world_plots)
	var sha_tmp_path := "user://smoke_photo_test.bin"
	var tf := FileAccess.open(sha_tmp_path, FileAccess.WRITE)
	if tf != null:
		tf.store_string("sis-simulator-onboard-smoke")
		tf.close()
	var sha_hex := onboard_cam.compute_file_sha256(sha_tmp_path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(sha_tmp_path))
	if not bool(fp_ob.get("nadir_mode", false)) or float(fp_ob.get("gsd_cm_px", 0.0)) <= 0.0 or sha_hex.length() != 64:
		push_error("FLIGHT_ONBOARD_CAMERA_FAILED")
		get_tree().quit(19)
		return
	# WORLDS-EXP00-D: FARM world + 6 identifiable plots + nadir capture footprint + 20 switches across all 4 worlds
	if not _apply_world("FARM") or world_plots.size() != 6:
		push_error("FLIGHT_FARM_WORLD_FAILED")
		get_tree().quit(20)
		return
	var fp_farm := onboard_cam.estimate_ground_footprint(35.0, -90.0, 80.0, Vector3(0.0, 35.25, -36.0), 0.0, world_plots)
	if not bool(fp_farm.get("nadir_mode", false)) or (fp_farm.get("covered_plots", []) as Array).is_empty():
		push_error("FLIGHT_FARM_FOOTPRINT_FAILED")
		get_tree().quit(21)
		return
	for sw_i in range(20):
		var tw: String = WORLD_ORDER[sw_i % WORLD_ORDER.size()]
		if not _apply_world(tw) or world_loader.get_world_child_count() != 1:
			push_error("FLIGHT_4WORLD_SWITCH_FAILED")
			get_tree().quit(22)
			return
	# SESSION-EXP00-A: ACK + duplicate command_id rejection + idempotent result emission
	var ack_test := _handle_academy_command({
		"command_id": "cmd-sess-a1",
		"session_id": "11111111-1111-4111-8111-111111111111",
		"world_id": "ARENA",
		"experience_id": "ARENA-GAME-001",
		"operation_mode": "game",
		"operation_mode_label": "GAME",
		"scenario": "LIVRE",
		"mission_title": "Arena Precision",
		"game_time_limit_s": 120,
	}, true)
	var ack_dup := _handle_academy_command({
		"command_id": "cmd-sess-a1",
		"session_id": "11111111-1111-4111-8111-111111111111",
		"world_id": "LEGACY",
	}, true)
	_emit_session_result("completed")
	var first_res_ts := _session_result_sent
	_emit_session_result("completed")
	if ack_test != "loaded" or ack_dup != "duplicate" or str(academy.last_ack_payload.get("ack_state", "")) != "loaded" or not first_res_ts or str(academy.last_result_payload.get("session_id", "")) != "11111111-1111-4111-8111-111111111111":
		push_error("FLIGHT_SESSION_ACK_RESULT_FAILED")
		get_tree().quit(23)
		return
	# GAME-EXP01-A (G03): PAMPA-GAME-001 target framing, occlusion rejection, no duplicate photo score, and FARM-GAME-001
	var pampa_cmd := _handle_academy_command({
		"command_id": "cmd-pampa-game-001",
		"session_id": "22222222-2222-4222-8222-222222222222",
		"world_id": "PAMPA",
		"experience_id": "PAMPA-GAME-001",
		"operation_mode": "game",
		"operation_mode_label": "GAME",
		"scenario": "LIVRE",
		"mission_title": "Cadê o boi?",
		"game_time_limit_s": 180,
	}, true)
	if pampa_cmd != "loaded" or not mission_rt.active or game.active:
		push_error("FLIGHT_PAMPA_GAME_ACTIVATE_FAILED")
		get_tree().quit(24)
		return
	drone.position = Vector3(0.0, 12.0, 0.0)
	heading = 0.0
	gimbal_deg = -10.0
	onboard_cam.sync_pose(drone.position, heading, gimbal_deg, 1.0)
	var miss_away := mission_rt.on_photo(drone.position, onboard_cam.cam, world_targets, ops.obstacles)
	drone.position = Vector3(12.0, 1.05, -37.7)
	var to_b17_occ := Vector3(34.0, 0.75, -56.0) - drone.position
	heading = atan2(-to_b17_occ.x, -to_b17_occ.z)
	gimbal_deg = rad_to_deg(atan2(to_b17_occ.y, Vector2(to_b17_occ.x, to_b17_occ.z).length()))
	onboard_cam.sync_pose(drone.position, heading, gimbal_deg, 1.0)
	var miss_occ := mission_rt.on_photo(drone.position, onboard_cam.cam, world_targets, ops.obstacles)
	drone.position = Vector3(34.0, 12.25, -38.0)
	var to_b17 := Vector3(34.0, 0.75, -56.0) - drone.position
	heading = atan2(-to_b17.x, -to_b17.z)
	gimbal_deg = rad_to_deg(atan2(to_b17.y, Vector2(to_b17.x, to_b17.z).length()))
	onboard_cam.sync_pose(drone.position, heading, gimbal_deg, 1.0)
	var loc_ev := mission_rt.step(0.1, drone.position, true, onboard_cam.cam, world_targets, ops.obstacles)
	var hit_photo := mission_rt.on_photo(drone.position, onboard_cam.cam, world_targets, ops.obstacles)
	var dup_photo := mission_rt.on_photo(drone.position, onboard_cam.cam, world_targets, ops.obstacles)
	var land_msg := mission_rt.on_landing(0.5, 1.0)
	if int(miss_away.get("awarded", -1)) != 0 or int(miss_occ.get("awarded", -1)) != 0 or str(miss_occ.get("reason", "")) != "occluded" or str(loc_ev.get("event", "")) != "OBJECTIVE" or int(hit_photo.get("awarded", 0)) != 400 or int(dup_photo.get("awarded", -1)) != 0 or mission_rt.score != 1000 or mission_rt.medal != "OURO" or land_msg.is_empty():
		push_error("FLIGHT_PAMPA_G03_FAILED")
		get_tree().quit(25)
		return
	var farm_cmd := _handle_academy_command({
		"command_id": "cmd-farm-game-001",
		"session_id": "33333333-3333-4333-8333-333333333333",
		"world_id": "FARM",
		"experience_id": "FARM-GAME-001",
		"operation_mode": "game",
		"operation_mode_label": "GAME",
		"scenario": "LIVRE",
		"mission_title": "Olhar de pesquisador",
		"game_time_limit_s": 240,
	}, true)
	if farm_cmd != "loaded" or not mission_rt.active or mission_rt.objectives.size() != 4:
		push_error("FLIGHT_FARM_GAME_ACTIVATE_FAILED")
		get_tree().quit(26)
		return
	# Arcade UI, Avatar, Hall of Fame, and World Selector smoke test (isolated temp files)
	mission_rt.set_inactive()
	var smoke_hof := "user://smoke_test_hof.json"
	var smoke_prof := "user://smoke_test_profile.json"
	game.hall.configure_paths(smoke_hof, smoke_prof)
	game.hall.load_all()
	_apply_world("LEGACY")
	game.set_active(true, 120.0)
	game.select_avatar("valkyrie")
	game.set_player_name("PILOTO SMOKE")
	game.set_wind_config("ALEATORIO", 3)
	game.set_world_choice("ARENA")
	_apply_world("ARENA")
	game.start_run(120.0)
	var g_snap_smoke := game.get_snapshot(Vector3.ZERO, Vector3.ZERO)
	if game.phase != "PLAYING" or game.avatar_id != "valkyrie" or game.player_name != "PILOTO SMOKE" or str(g_snap_smoke.get("wind_profile", "")) != "ALEATORIO" or int(g_snap_smoke.get("gust_mode", -1)) != 3 or str(g_snap_smoke.get("selected_world_id", "")) != "ARENA":
		push_error("FLIGHT_GAME_ARCADE_START_FAILED")
		get_tree().quit(30)
		return
	for idx in range(game.checkpoints.size()):
		var cp_d: Dictionary = game.checkpoints[idx]
		var cp_pos: Vector3 = cp_d["pos"]
		var ry: float = deg_to_rad(float(cp_d.get("rot_y", 0.0)))
		var norm: Vector3 = Vector3(sin(ry), 0.0, cos(ry)).normalized()
		game.step(0.05, cp_pos + norm * 2.5, true)
		var ev := game.step(0.05, cp_pos - norm * 2.5, true)
		if str(ev.get("event", "")) != "CHECKPOINT":
			push_error("FLIGHT_GAME_ARCADE_CP_FAILED")
			get_tree().quit(31)
			return
		if idx == 0 and game.score != 150:
			push_error("FLIGHT_GAME_ARCADE_CP1_SCORE_FAILED")
			get_tree().quit(32)
			return
	if game.streak != game.checkpoints.size() or game.on_photo() != 50:
		push_error("FLIGHT_GAME_ARCADE_STREAK_PHOTO_FAILED")
		get_tree().quit(33)
		return
	var g_land_msg := game.on_landing(0.4, 0.8)
	if g_land_msg.is_empty() or game.phase != "RESULTS" or game.outcome != "VICTORY" or not bool(game.last_record_result.get("in_hall", false)):
		push_error("FLIGHT_GAME_ARCADE_RESULTS_FAILED")
		get_tree().quit(34)
		return
	var check_hall := GameHall.new()
	check_hall.configure_paths(smoke_hof, smoke_prof)
	check_hall.load_all()
	var found_smoke := false
	for item in check_hall.get_entries():
		if str(item.get("player_name", "")) == "PILOTO SMOKE":
			found_smoke = true
	if not found_smoke:
		push_error("FLIGHT_GAME_ARCADE_PERSIST_FAILED")
		get_tree().quit(35)
		return
	game.reset_hall()
	game.set_active(false)
	game_ui.close_all()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(smoke_hof))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(smoke_prof))
	game.hall.configure_paths(GameHall.DEFAULT_HALL_PATH, GameHall.DEFAULT_PROFILE_PATH)
	game.hall.load_all()
	_apply_academy_state({"operation_mode": "local", "operation_mode_label": "LOCAL", "scenario": "LIVRE", "experience_id": "", "session_id": ""}, true)
	if not _test_parallel_exp01_a():
		get_tree().quit(36)
		return
	if not _test_rc2_handsfree():
		get_tree().quit(37)
		return
	# Audio BGM, polyphonic SFX, mission elapsed_s, and Hall >5 checkpoint normalization
	var mus_prev := sfx.music_enabled
	var mus_toggled := sfx.toggle_music()
	if mus_toggled == mus_prev:
		push_error("FLIGHT_AUDIO_MUSIC_TOGGLE_FAILED")
		get_tree().quit(38)
		return
	sfx.set_music_enabled(true)
	sfx.play_event("photo")
	sfx.play_event("photo_bonus")
	sfx.update_bgm(0.05, true, true, false, false, false)
	_apply_world("PAMPA")
	mission_rt.configure_for_experience("PAMPA-GAME-001", "game", 180.0)
	mission_rt.step(0.25, Vector3(0.0, 5.0, 0.0), true, onboard_cam.cam, world_targets, ops.obstacles)
	var m_snap_t := mission_rt.get_snapshot()
	if float(m_snap_t.get("elapsed_s", 0.0)) <= 0.0:
		push_error("FLIGHT_MISSION_ELAPSED_FAILED")
		get_tree().quit(39)
		return
	var tmp_hof := "user://smoke_audio_hof.json"
	var tmp_prof := "user://smoke_audio_prof.json"
	game.hall.configure_paths(tmp_hof, tmp_prof)
	game.hall.load_all()
	var norm7 := game.hall._normalize_entry({"checkpoints": 7, "total_cp": 7, "world_id": "ARENA"})
	var ext_rec := game.record_external_mission(m_snap_t, "TIMEOUT", "PAMPA")
	if int(norm7.get("checkpoints", 0)) != 7 or not bool(ext_rec.get("in_hall", false)) or game.last_run_kind != "mission" or game.elapsed_s <= 0.0:
		push_error("FLIGHT_HALL_MISSION_RECORD_FAILED")
		get_tree().quit(40)
		return
	mission_rt.set_inactive()
	game.set_active(false)
	game_ui.close_all()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_hof))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_prof))
	game.hall.configure_paths(GameHall.DEFAULT_HALL_PATH, GameHall.DEFAULT_PROFILE_PATH)
	game.hall.load_all()
	_apply_world("LEGACY")
	_apply_scenario("LIVRE")
	for i in range(4):
		view = i
		await get_tree().physics_frame
		await get_tree().process_frame
	view = 0
	await get_tree().process_frame
	print("FLIGHT_SMOKE_READY scene=", scene_name)
	print("FLIGHT_EXP00_B_READY cameras=4 rotors=", visuals.rotors.size())
	print("FLIGHT_RC2_FULL_READY")
	print("FLIGHT_OPS_CHALLENGES_READY")
	print("FLIGHT_ACADEMY_SYNC_READY")
	print("FLIGHT_GAME_MODE_READY")
	print("FLIGHT_GAME_ARCADE_READY")
	print("FLIGHT_COPILOT_READY")
	print("FLIGHT_AUDIO_READY")
	print("FLIGHT_WORLDS_EXP00_A_READY")
	print("FLIGHT_WORLDS_EXP00_B_READY")
	print("FLIGHT_WORLDS_EXP00_C_READY")
	print("FLIGHT_WORLDS_EXP00_D_READY")
	print("FLIGHT_SESSION_EXP00_A_READY")
	print("FLIGHT_GAME_EXP01_A_READY")
	print("FLIGHT_PARALLEL_EXP01_A_READY")
	print("FLIGHT_RC2_HANDSFREE_READY")
	get_tree().quit(0)

func _test_rc2_handsfree() -> bool:
	var smoke_hof2 := "user://smoke_rc2_hof.json"
	var smoke_prof2 := "user://smoke_rc2_prof.json"
	game.hall.configure_paths(smoke_hof2, smoke_prof2)
	game.hall.load_all()

	_focus_override = 0
	source = "RC2"
	rc.bridge_online = true
	rc.valid = true
	rc.last_fresh = Time.get_ticks_msec()
	rc.axes = Vector4.ZERO
	rc.dials = Vector2.ZERO

	# 1) Opening Quick Menu while airborne auto-engages Flight Pause safely
	armed = true
	airborne = true
	drone.position = Vector3(0.0, floor_y + 7.0, -5.0)
	flight_pause = false
	_toggle_rc2_menu()
	if not rc2_menu.is_open() or not flight_pause:
		push_error("FLIGHT_RC2_QM_OPEN_FAILED")
		return false

	# Navigate to index 7 ("cycle_mode") while unfocused
	rc.dials = Vector2(0.0, 0.0)
	_physics_process(0.05) # clears _wait_dials_neutral
	var prev_mode := mode
	rc2_menu.selected_idx = 7 # cycle_mode
	rc.dials = Vector2(0.0, 0.85) # Dial R+ confirms
	_physics_process(0.05)
	if mode == prev_mode:
		push_error("FLIGHT_RC2_QM_ACTION_FAILED")
		return false
	rc.dials = Vector2(0.0, -0.85) # Dial R- closes Quick Menu
	_physics_process(0.05)
	if rc2_menu.is_open() or flight_pause:
		push_error("FLIGHT_RC2_QM_CLOSE_FAILED")
		return false

	# 2) Stick-Up takeoff arm (0.45s after neutral) & Stick-Down ground disarm (1.1s) completely without Spacebar
	armed = false
	airborne = false
	drone.position = spawn
	_reset_rc2_arm_state()
	rc.dials = Vector2.ZERO
	_rc2_dial_cooldown = 0.0
	rc.axes = Vector4(0.0, 0.0, 0.85, 0.0)
	for _j in range(10):
		_physics_process(0.06)
	if armed:
		push_error("FLIGHT_RC2_PRE_NEUTRAL_ARM_FAILED")
		return false
	rc.axes = Vector4.ZERO
	_physics_process(0.05) # sees neutral
	rc.axes = Vector4(0.0, 0.0, 0.85, 0.0)
	for _k in range(9):
		_physics_process(0.06)
	if not armed:
		push_error("FLIGHT_RC2_STICK_UP_ARM_FAILED")
		return false
	airborne = false
	drone.position = spawn
	velocity = Vector3.ZERO
	rc.axes = Vector4(0.0, 0.0, -0.85, 0.0)
	for _d in range(20):
		_physics_process(0.06)
	if armed:
		push_error("FLIGHT_RC2_STICK_DOWN_DISARM_FAILED")
		return false

	# 3) Navigate Game Lobby with RC 2 completely unfocused & confirm via physical shutter_seq / csc_seq
	armed = false
	airborne = false
	drone.position = spawn
	_reset_rc2_arm_state()
	_seqs_initialized = false
	rc.rc2 = {"shutter_seq": 0, "csc_seq": 0}
	game.set_world_choice("LEGACY")
	_enter_game_mode(false)
	_physics_process(0.05) # update_state sets _lobby_panel.visible & initializes _seen_seqs
	rc.axes = Vector4.ZERO
	rc.dials = Vector2.ZERO
	_physics_process(0.05) # init modal & wait neutral
	rc.axes = Vector4(0.8, 0.0, 0.0, 0.0) # Right stick right -> cycle world LEGACY -> ARENA
	_physics_process(0.05)
	if current_world_id != "ARENA":
		push_error("FLIGHT_RC2_LOBBY_WORLD_FAILED")
		return false
	rc.axes = Vector4.ZERO
	rc.rc2["shutter_seq"] = int(_seen_seqs.get("shutter_seq", 0)) + 1
	_physics_process(0.05) # Foto / shutter button confirms Start Game
	if game.phase != "PLAYING" or game.experience_id != "ARENA-GAME-001":
		push_error("FLIGHT_RC2_LOBBY_PLAY_FAILED")
		return false

	# Also verify CSC drone-start command confirms Lobby without mouse or focus
	_enter_game_mode(false)
	_physics_process(0.05)
	rc.rc2["csc_seq"] = int(_seen_seqs.get("csc_seq", 0)) + 1
	_physics_process(0.05)
	if game.phase != "PLAYING":
		push_error("FLIGHT_RC2_LOBBY_CSC_FAILED")
		return false

	rc.rc2 = {}
	_seqs_initialized = false

	game.set_active(false)
	game_ui.close_all()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(smoke_hof2))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(smoke_prof2))
	game.hall.configure_paths(GameHall.DEFAULT_HALL_PATH, GameHall.DEFAULT_PROFILE_PATH)
	game.hall.load_all()
	_focus_override = -1
	_window_focused = true
	_was_failsafe = false
	_was_modal_open = false
	_rc2_dial_cooldown = 0.0
	_reset_rc2_arm_state()
	rc.bridge_online = false
	rc.valid = false
	rc.last_fresh = -1
	rc.axes = Vector4.ZERO
	rc.dials = Vector2.ZERO
	mode = 1
	return true

func _test_parallel_exp01_a() -> bool:
	var smoke_env := "user://smoke_op_env.json"
	var prev_photo := photo_count
	source = "RC2"
	rc.bridge_online = true
	rc.valid = true
	rc.last_fresh = Time.get_ticks_msec()
	rc.axes = Vector4(0.3, 0.2, 0.4, 0.0)
	_focus_override = 0

	var c1 := op_env.evaluate_control_state(source, rc.fresh(), rc.bridge_online, rc.valid, _is_window_focused(), false, false, false)
	if bool(c1["failsafe_disarm"]) or not bool(c1["allow_rc2_control"]) or not bool(c1["parallel_active"]) or bool(c1["allow_keyboard_flight"]) or bool(c1["allow_keyboard_shortcuts"]) or bool(c1["allow_keyboard_camera"]):
		push_error("FLIGHT_PARALLEL_EVAL_FAILED")
		return false
	if _input_axes().distance_to(Vector4(0.3, 0.2, 0.4, 0.0)) > 0.001:
		push_error("FLIGHT_PARALLEL_RC2_AXES_FAILED")
		return false

	armed = true
	airborne = true
	drone.position = Vector3(0.0, floor_y + 8.0, -10.0)
	rth_active = true
	rth_phase = "RETURN"
	recording = true
	_physics_process(0.05)
	if not armed or not rth_active or not recording:
		push_error("FLIGHT_PARALLEL_FOCUS_LOSS_BROKE_RC2")
		return false

	# Keyboard shortcuts & flight axes must be ignored when unfocused
	var ev_k := InputEventKey.new()
	ev_k.pressed = true
	ev_k.physical_keycode = KEY_K
	_unhandled_key_input(ev_k)
	var ev_r := InputEventKey.new()
	ev_r.pressed = true
	ev_r.physical_keycode = KEY_R
	_unhandled_key_input(ev_r)
	if photo_count != prev_photo or not armed:
		push_error("FLIGHT_PARALLEL_KEY_ISOLATION_FAILED")
		return false

	# Actual RC2 link loss triggers failsafe; reconnect must NOT auto-arm
	rc.valid = false
	rc.last_fresh = -1
	_physics_process(0.05)
	if armed or rth_active:
		push_error("FLIGHT_PARALLEL_RC2_FAILSAFE_FAILED")
		return false
	rc.valid = true
	rc.last_fresh = Time.get_ticks_msec()
	_physics_process(0.05)
	if armed:
		push_error("FLIGHT_PARALLEL_AUTO_REARM_FAILED")
		return false

	# Keyboard mode keeps focus-loss failsafe and zeroes axes when unfocused
	source = "TECLADO"
	if _input_axes() != Vector4.ZERO:
		push_error("FLIGHT_PARALLEL_KB_AXES_UNFOCUSED_FAILED")
		return false
	armed = true
	airborne = true
	rth_active = true
	rth_phase = "RETURN"
	_focus_override = 1
	_physics_process(0.05)
	if not armed:
		push_error("FLIGHT_PARALLEL_KB_FOCUSED_FAILED")
		return false
	_focus_override = 0
	_physics_process(0.05)
	if armed or rth_active:
		push_error("FLIGHT_PARALLEL_KB_FAILSAFE_FAILED")
		return false

	# Monitor fallback & preferences persistence
	var rec_scr := op_env.resolve_valid_screen(1, 1)
	if int(rec_scr["index"]) != 0 or not bool(rec_scr["recovered"]):
		push_error("FLIGHT_PARALLEL_SCREEN_RECOVERY_FAILED")
		return false
	env_ui.open()
	if not env_ui.is_open():
		push_error("FLIGHT_PARALLEL_ENV_UI_OPEN_FAILED")
		return false
	env_ui.close()
	var env_test := OperationEnv.new()
	env_test.configure_path(smoke_env)
	env_test.op_mode = "ESTACAO"
	env_test.screen_index = 1
	env_test.window_mode = "FULLSCREEN"
	env_test.max_fps = 60
	env_test.quality = "ALTA"
	env_test.audio_out = "default"
	env_test.save_prefs()
	var env_reload := OperationEnv.new()
	env_reload.configure_path(smoke_env)
	env_reload.load_prefs()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(smoke_env))
	if env_reload.op_mode != "ESTACAO" or env_reload.screen_index != 1 or env_reload.window_mode != "FULLSCREEN" or env_reload.max_fps != 60 or env_reload.quality != "ALTA" or env_reload.audio_out != "default":
		push_error("FLIGHT_PARALLEL_PREFS_PERSIST_FAILED")
		return false

	_focus_override = -1
	_window_focused = true
	_was_failsafe = false
	source = "RC2"
	rc.bridge_online = false
	rc.valid = false
	rc.last_fresh = -1
	rc.axes = Vector4.ZERO
	armed = false
	airborne = false
	recording = false
	rth_active = false
	rth_phase = "IDLE"
	Engine.max_fps = 0
	return true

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
			world_loader.lock_custom_scene(imported, path.get_file() + " (visual; sem colisão)")
			ops.obstacles = []
			world_targets = []
			world_plots = []
			world_no_land_zones = []
			current_world_id = "CUSTOM_SCENE"
			scene_name = path.get_file() + " (visual; sem colisão)"
		elif arg.begins_with("--audio-out="):
			audio_out_pref = arg.trim_prefix("--audio-out=").strip_edges().to_lower()
			_audio_arg_explicit = true
		elif arg.begins_with("--world="):
			_startup_world_arg = arg.trim_prefix("--world=").strip_edges().to_upper()
		elif arg == "--parallel":
			_cli_env_overrides["op_mode"] = "PARALELA"
		elif arg == "--station":
			_cli_env_overrides["op_mode"] = "ESTACAO"
		elif arg == "--conventional":
			_cli_env_overrides["op_mode"] = "CONVENCIONAL"
		elif arg.begins_with("--screen="):
			var scr_raw := int(arg.trim_prefix("--screen=").strip_edges())
			_cli_env_overrides["screen_index"] = maxi(0, scr_raw - 1)
		elif arg == "--fullscreen":
			_cli_env_overrides["window_mode"] = "FULLSCREEN"
		elif arg == "--windowed":
			_cli_env_overrides["window_mode"] = "WINDOWED"
		elif arg == "--maximized":
			_cli_env_overrides["window_mode"] = "MAXIMIZED"
		elif arg.begins_with("--max-fps="):
			var fps_raw := int(arg.trim_prefix("--max-fps=").strip_edges())
			_cli_env_overrides["max_fps"] = clampi(fps_raw, 0, 240)
		elif arg.begins_with("--quality="):
			_cli_env_overrides["quality"] = arg.trim_prefix("--quality=").strip_edges().to_upper()
		elif arg.begins_with("--server="):
			_startup_mp_server = arg.trim_prefix("--server=").strip_edges()
		elif arg.begins_with("--room="):
			_startup_mp_room = arg.trim_prefix("--room=").strip_edges().to_upper()
		elif arg == "--host-room":
			_startup_mp_host = true
		elif arg.begins_with("--player="):
			game.set_player_name(arg.trim_prefix("--player=").strip_edges())

	return true

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	layer.add_child(touch_ui)
	layer.add_child(game_ui)
	layer.add_child(env_ui)
	layer.add_child(rc2_menu)
	touch_ui.action_triggered.connect(_on_touch_action)
	rc2_menu.action_triggered.connect(_on_rc2_menu_action)
	rc2_menu.cursor_moved.connect(func() -> void: sfx.play_event("ui_move"))
	rc2_menu.closed.connect(_on_rc2_menu_closed)
	game_ui.play_requested.connect(_on_game_play_requested)
	game_ui.resume_requested.connect(_on_game_resume_requested)
	game_ui.avatar_selected.connect(_on_game_avatar_selected)
	game_ui.player_name_changed.connect(_on_game_player_name_changed)
	game_ui.time_limit_selected.connect(_on_game_time_limit_selected)
	game_ui.wind_profile_selected.connect(_on_game_wind_profile_selected)
	game_ui.gust_mode_selected.connect(_on_game_gust_mode_selected)
	game_ui.world_selected.connect(_on_game_world_selected)
	game_ui.train_in_world_requested.connect(_on_game_train_in_world)
	game_ui.hall_reset_requested.connect(_on_game_hall_reset)
	game_ui.menu_toggled.connect(_on_game_menu_toggled)
	game_ui.hall_toggled.connect(_on_game_hall_toggled)
	game_ui.exit_game_requested.connect(_exit_game_mode)
	game_ui.music_toggled.connect(_toggle_game_music)
	game_ui.sound_toggled.connect(func() -> void: _execute_action("toggle_sound"))
	game_ui.nav_moved.connect(func() -> void: sfx.play_event("ui_move"))
	game_ui.nav_back.connect(func() -> void: sfx.play_event("ui_back"))
	game_ui.mp_create_room_requested.connect(_on_mp_create_room)
	game_ui.mp_join_room_requested.connect(_on_mp_join_room)
	game_ui.mp_leave_room_requested.connect(_on_mp_leave_room)
	env_ui.op_mode_selected.connect(_on_env_op_mode_selected)
	env_ui.screen_selected.connect(_on_env_screen_selected)
	env_ui.window_mode_selected.connect(_on_env_window_mode_selected)
	env_ui.max_fps_selected.connect(_on_env_max_fps_selected)
	env_ui.quality_selected.connect(_on_env_quality_selected)
	env_ui.source_selected.connect(_on_env_source_selected)
	env_ui.audio_out_selected.connect(_on_env_audio_out_selected)
	env_ui.music_enabled_selected.connect(_on_env_music_selected)
	env_ui.refresh_screens_requested.connect(_on_env_refresh_screens)
	env_ui.closed.connect(func() -> void: sfx.play_event("ui_select"))

func _apply_avatar_visuals() -> void:
	if game.active or mission_rt.active or game.phase == "LOBBY" or game.phase == "RESULTS":
		var av := GameAvatars.get_by_id(game.avatar_id)
		visuals.set_drone_theme(av["shell"], av["accent"], true)
	else:
		visuals.set_drone_theme(Color("c5cbd0"), Color("38bdf8"), false)

func _enter_game_mode(open_hall: bool = false) -> void:
	local_game_mode = true
	_local_mission_run = false
	armed = false
	airborne = false
	flight_pause = false
	rth_active = false
	rth_phase = "IDLE"
	_reset_rc2_arm_state()
	velocity = Vector3.ZERO
	mission_rt.set_inactive()
	var target_w := game.selected_world_id if _startup_world_arg.is_empty() else _startup_world_arg
	if not (target_w in WORLD_ORDER):
		target_w = "LEGACY"
	game.set_world_choice(target_w)
	if target_w != current_world_id and not world_loader.custom_scene_locked:
		_apply_world(target_w)
	_apply_scenario("LIVRE")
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
	_local_mission_run = false
	mission_rt.set_inactive()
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
	_reset_rc2_arm_state()
	velocity = Vector3.ZERO
	var target_w := game.selected_world_id
	if not (target_w in WORLD_ORDER):
		target_w = "LEGACY"
	if target_w != current_world_id and not world_loader.custom_scene_locked:
		_apply_world(target_w)
	drone.position = spawn
	home_pos = spawn
	heading = 0.0
	drone.rotation.y = 0.0
	view = 0
	last_view = -1
	world_loader.set_home_marker(home_pos)
	ops.reset_session()
	ops.configure_wind(game.wind_profile, game.gust_mode)
	ops.gnss_enabled = true
	ops.apas_enabled = true
	_flight_trail.clear()
	game_ui.close_hall()

	var exp_id: String = str(WORLD_GAME_EXPERIENCES.get(target_w, "LEGACY-GAME-001"))
	current_experience_id = exp_id
	var use_limit := limit_s if limit_s > 0.0 else game.time_limit_s
	if mission_rt.configure_for_experience(exp_id, "game", use_limit):
		_local_mission_run = true
		game.set_active(false)
		game.phase = "PLAYING"
		game.outcome = ""
		game.collisions_in_run = 0
		ops.mission_goal = "GAME %s: Localize/fotografe os alvos (K) e pouse no Home Pad!" % target_w
	else:
		_local_mission_run = false
		mission_rt.set_inactive()
		game.configure_for_experience(exp_id, "game", use_limit)
		game.start_run(use_limit)
		ops.mission_goal = "GAME %s: Passe pelos %d anéis, faça fotos (K) e pouse no Home Pad!" % [target_w, game.checkpoints.size()]

	_apply_avatar_visuals()
	sfx.play_event("game_start")
	_toast("MODO GAME [%s] • %s PRONTO!" % [target_w, game.player_name])

func _on_game_play_requested(limit_s: float) -> void:
	_start_game_run(limit_s)

func _on_game_resume_requested() -> void:
	if game.phase == "LOBBY":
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

func _on_game_world_selected(wid: String) -> void:
	if armed or airborne:
		_toast("POUSE E DESARME PARA TROCAR DE MUNDO")
		return
	game.set_world_choice(wid)
	if wid != current_world_id and not world_loader.custom_scene_locked:
		_apply_world(wid)
	sfx.play_event("ui_select")

func _on_game_train_in_world(wid: String) -> void:
	if armed or airborne:
		_toast("POUSE E DESARME PARA TROCAR DE MUNDO")
		return
	local_game_mode = false
	_local_mission_run = false
	game.set_world_choice(wid)
	if wid != current_world_id and not world_loader.custom_scene_locked:
		_apply_world(wid)
	mission_rt.set_inactive()
	game.set_active(false)
	game_ui.close_all()
	_apply_avatar_visuals()
	_apply_scenario("LIVRE")
	ops.configure_wind(game.wind_profile, game.gust_mode)
	sfx.play_event("ui_select")
	_toast("TREINAMENTO LIVRE • MUNDO %s (%s)" % [current_world_id, scene_name])

func _cycle_world_local() -> void:
	if armed or airborne:
		_toast("POUSE E DESARME PARA TROCAR DE MUNDO")
		return
	if world_loader.custom_scene_locked:
		_toast("CENA --scene ATIVA")
		return
	var idx := WORLD_ORDER.find(current_world_id)
	var next_w: String = WORLD_ORDER[(idx + 1) % WORLD_ORDER.size()]
	if _apply_world(next_w):
		game.set_world_choice(next_w)
		_apply_scenario("LIVRE")
		sfx.play_event("ui_select")
		_toast("MUNDO: %s • %s" % [current_world_id, scene_name])

func _on_game_hall_reset() -> void:
	game.reset_hall()
	sfx.play_event("ui_select")
	_toast("HALL DE PONTUAÇÃO RESTAURADO")

func _on_game_menu_toggled() -> void:
	if not (game.active or mission_rt.active or game.phase == "LOBBY" or game.phase == "RESULTS"):
		_enter_game_mode(false)
		return
	if game_ui.showing_hall:
		game_ui.close_hall()
		return
	if game.phase == "PLAYING":
		game.open_lobby()
	elif game.phase == "LOBBY" and (game.started or mission_rt.started) and not (game.finished or mission_rt.finished):
		game.phase = "PLAYING"
	elif game.phase == "RESULTS":
		game.open_lobby()
	sfx.play_event("ui_select")

func _on_game_hall_toggled() -> void:
	if game_ui.showing_hall:
		game_ui.close_hall()
		sfx.play_event("ui_select")
		return
	if not (game.active or mission_rt.active or game.phase == "LOBBY" or game.phase == "RESULTS"):
		_enter_game_mode(true)
	else:
		game_ui.open_hall()
		sfx.play_event("ui_select")

func _on_touch_action(action_name: String) -> void:
	match action_name:
		"toggle_game_mode":
			_on_game_menu_toggled()
		"toggle_env_ui":
			_toggle_env_ui()
		"cycle_world":
			_cycle_world_local()
		"next_scenario":
			var idx := OpsSystems.SCENARIO_ORDER.find(ops.scenario)
			_apply_scenario(OpsSystems.SCENARIO_ORDER[(idx + 1) % OpsSystems.SCENARIO_ORDER.size()])
		"cycle_wind":
			var w_idx := OpsSystems.WIND_PROFILES.find(ops.wind_profile)
			var nxt_prof: String = OpsSystems.WIND_PROFILES[(w_idx + 1) % OpsSystems.WIND_PROFILES.size()]
			ops.configure_wind(nxt_prof)
			if game.active or mission_rt.active or game.phase == "LOBBY":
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
	if game_ui.is_modal_open():
		return
	if armed:
		if not airborne:
			armed = false
			rth_active = false
			rth_phase = "IDLE"
			flight_pause = false
			sfx.play_event("disarm")
			_toast("CSC: MOTORES DESARMADOS")
	elif source == "RC2" and rc.fresh() and not ops.battery_empty:
		armed = true
		flight_pause = false
		sfx.play_event("arm")
		_toast("CSC: MOTORES ARMADOS")

func _toggle_flight_pause() -> void:
	if rth_active:
		rth_active = false
		rth_phase = "IDLE"
	flight_pause = not flight_pause
	_toast("FLIGHT PAUSE ATIVO" if flight_pause else "FLIGHT PAUSE LIBERADO")

func _set_home() -> void:
	home_pos = Vector3(drone.position.x, floor_y, drone.position.z)
	world_loader.set_home_marker(home_pos)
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
	var g_bonus := 0
	if mission_rt.active:
		onboard_cam.sync_pose(drone.position, heading, gimbal_deg, zoom_factor)
		var m_res := mission_rt.on_photo(drone.position, onboard_cam.cam, world_targets, ops.obstacles)
		g_bonus = int(m_res.get("awarded", 0))
		if g_bonus > 0:
			sfx.play_event("all_rings_done" if bool(m_res.get("all_done", false)) else "photo_bonus")
			var msg_suffix := "VOLTE E POUSE NO HOME PAD!" if bool(m_res.get("all_done", false)) else "OBJETIVO CONCLUÍDO"
			_toast("ALVO %s PHOTO (+%d PTS) • %s" % [str(m_res.get("target_id", "")), g_bonus, msg_suffix])
		else:
			_toast("FOTO #%d (alvo fora de enquadramento ou já registrado: %s)" % [photo_count, str(m_res.get("reason", ""))])
	elif game.active:
		g_bonus = game.on_photo()
		if g_bonus > 0:
			sfx.play_event("photo_bonus")
			_toast("FOTO #%d (+%d PTS GAME!)" % [photo_count, g_bonus])
		else:
			_toast("FOTO #%d CAPTURADA" % photo_count)
	else:
		_toast("FOTO #%d CAPTURADA" % photo_count)
	if not _capture_dir_ready(dry_run):
		var meta_only: Dictionary = _build_photo_metadata()
		onboard_cam.capture_to_disk("", meta_only, true)
		return
	var sess_slug: String = current_session_id if not current_session_id.is_empty() else "local"
	var pic_dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join("SIS-SIMULATOR").path_join("sessions").path_join(sess_slug)
	DirAccess.make_dir_recursive_absolute(pic_dir)
	var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	var fname := "photo_%s_%03d" % [stamp, photo_count]
	var base := pic_dir.path_join(fname)
	var meta_done: Dictionary = await onboard_cam.capture_to_disk(base, _build_photo_metadata(), false)
	if _last_photo_evidence.size() < 40:
		_last_photo_evidence.append({
			"kind": "photo",
			"rel_path": "sessions/%s/%s.png" % [sess_slug, fname],
			"sha256": str(meta_done.get("sha256", "")),
			"meta": {"alt_m": meta_done.get("alt_m", 0.0), "gimbal_deg": meta_done.get("gimbal_deg", 0.0)},
		})

func _capture_dir_ready(dry_run: bool) -> bool:
	return not dry_run and DisplayServer.get_name() != "headless"

func _build_photo_metadata() -> Dictionary:
	var alt_m: float = snappedf(drone.position.y - floor_y, 0.01)
	var fov_now: float = clampf(80.0 / maxf(zoom_factor, 1.0), 16.0, 80.0)
	var fp: Dictionary = onboard_cam.estimate_ground_footprint(alt_m, gimbal_deg, fov_now, drone.position, heading, world_plots)
	return {
		"type": "photo",
		"index": photo_count,
		"session_id": current_session_id,
		"world_id": current_world_id,
		"world_revision": world_loader.current_revision,
		"experience_id": current_experience_id,
		"scenario": ops.scenario,
		"alt_m": alt_m,
		"pos": [snappedf(drone.position.x, 0.01), snappedf(drone.position.z, 0.01)],
		"heading_deg": roundi(fposmod(rad_to_deg(-heading), 360.0)),
		"gimbal_deg": snappedf(gimbal_deg, 0.1),
		"zoom_factor": snappedf(zoom_factor, 0.1),
		"wind_ms": snappedf(ops.wind_speed_ms, 0.1),
		"battery_pct": snappedf(ops.battery_pct, 0.1),
		"footprint": fp,
	}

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

func _reset_rc2_arm_state() -> void:
	_rc2_neutral_seen = false
	_rc2_takeoff_hold_t = 0.0
	_rc2_disarm_hold_t = 0.0
	rc2_arm_progress = 0.0
	rc2_arm_hint = ""

func _reset_drone() -> void:
	if _session_running_sent and not _session_result_sent and not current_session_id.is_empty():
		_emit_session_result("aborted")
	armed = false
	airborne = false
	flight_pause = false
	rth_active = false
	rth_phase = "IDLE"
	_reset_rc2_arm_state()
	velocity = Vector3.ZERO
	drone.position = spawn
	home_pos = spawn
	world_loader.set_home_marker(home_pos)
	heading = 0.0
	last_view = -1
	ops.reset_session()
	_flight_trail.clear()
	if mission_rt.active or _local_mission_run:
		mission_rt.reset_run()
		game.phase = "PLAYING"
	elif game.active:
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
	world_loader.set_home_marker(home_pos)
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
			sfx.play_event("mode_switch")
			_toast("CÂMERA " + views[view])
		"toggle_hud":
			hud.details = not hud.details
		"flight_pause":
			_toggle_flight_pause()
			sfx.play_event("mode_switch")
		"toggle_rth":
			if rth_active:
				_cancel_rth("RTH CANCELADO")
			else:
				_start_rth()
		"set_home":
			_set_home()
			sfx.play_event("mode_switch")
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
			sfx.play_event("mode_switch")
			_toast("MODO " + mode_names[mode])
		"zoom_reset":
			zoom_factor = 1.0
			_toast("ZOOM 1.0x")
		"toggle_sound":
			_toast("SOM MUDO" if sfx.toggle_mute() else "SOM ATIVADO")
		"create_room":
			_trigger_create_or_announce_room()
		"cycle_audio_out":
			var out_lbl := sfx.cycle_output_device()
			audio_out_pref = "default" if out_lbl != "HDMI" else "hdmi"
			op_env.audio_out = audio_out_pref
			op_env.save_prefs()
			_toast("SAÍDA DE ÁUDIO: " + out_lbl)

func _toggle_env_ui() -> void:
	if env_ui.is_open():
		env_ui.close()
	else:
		if rc2_menu.is_open():
			rc2_menu.close()
		if game_ui.is_modal_open():
			game_ui.close_all()
		env_ui.open()
		sfx.play_event("ui_select")

func _toggle_rc2_menu() -> void:
	if rc2_menu.is_open():
		rc2_menu.close()
	else:
		if env_ui.is_open():
			env_ui.close()
		if game_ui.is_modal_open():
			return
		_menu_auto_paused = false
		if armed and airborne and not flight_pause:
			flight_pause = true
			_menu_auto_paused = true
		rc2_menu.open()
		sfx.play_event("ui_select")

func _on_rc2_menu_closed() -> void:
	_rc2_dial_cooldown = 0.45
	if _menu_auto_paused and not rth_active and armed and airborne:
		flight_pause = false
	_menu_auto_paused = false
	sfx.play_event("ui_select")

func _on_rc2_menu_action(action_name: String) -> void:
	if action_name == "flight_pause" or action_name == "toggle_rth" or action_name == "reset_drone":
		_menu_auto_paused = false
	if action_name == "reset_drone":
		_reset_drone()
	elif action_name == "toggle_arm":
		_toggle_arm()
	else:
		_on_touch_action(action_name)
	sfx.play_event("ui_select")

func _apply_and_save_env(toast_msg: String) -> void:
	var pres := op_env.apply_presentation(_sun, get_viewport())
	op_env.save_prefs()
	if bool(pres.get("recovered", false)):
		_toast(str(pres.get("reason", "Monitor recuperado para Monitor 1")))
	elif not toast_msg.is_empty():
		_toast(toast_msg)

func _on_env_op_mode_selected(mode_id: String) -> void:
	op_env.op_mode = mode_id if mode_id in OperationEnv.OP_MODES else "PARALELA"
	if op_env.op_mode == "ESTACAO" and op_env.window_mode == "WINDOWED":
		op_env.window_mode = "FULLSCREEN"
	_apply_and_save_env("MODALIDADE: " + str(OperationEnv.OP_MODE_LABELS.get(op_env.op_mode, op_env.op_mode)))
	sfx.play_event("ui_select")

func _on_env_screen_selected(scr_idx: int) -> void:
	op_env.screen_index = maxi(0, scr_idx)
	if op_env.is_wayland() and op_env.window_mode != "FULLSCREEN":
		_apply_and_save_env("MONITOR %d SELECIONADO (em Janela no Wayland use Super+Shift+←/→)" % (op_env.screen_index + 1))
	else:
		_apply_and_save_env("MONITOR %d SELECIONADO" % (op_env.screen_index + 1))
	sfx.play_event("ui_select")

func _on_env_window_mode_selected(win_mode: String) -> void:
	op_env.window_mode = win_mode if win_mode in OperationEnv.WINDOW_MODES else "WINDOWED"
	_apply_and_save_env("JANELA: " + str(OperationEnv.WINDOW_MODE_LABELS.get(op_env.window_mode, op_env.window_mode)))
	sfx.play_event("ui_select")

func _on_env_max_fps_selected(fps_limit: int) -> void:
	op_env.max_fps = clampi(fps_limit, 0, 240)
	_apply_and_save_env("LIMITE FPS: %s" % ("ILIMITADO" if op_env.max_fps == 0 else str(op_env.max_fps)))
	sfx.play_event("ui_select")

func _on_env_quality_selected(quality_id: String) -> void:
	op_env.quality = quality_id if quality_id in OperationEnv.QUALITY_PRESETS else "MEDIA"
	_apply_and_save_env("QUALIDADE: " + str(OperationEnv.QUALITY_LABELS.get(op_env.quality, op_env.quality)))
	sfx.play_event("ui_select")

func _on_env_source_selected(src_id: String) -> void:
	if airborne:
		_toast("POUSE ANTES DE TROCAR DISPOSITIVO")
		return
	var target_src := "TECLADO" if src_id == "TECLADO" else "RC2"
	if source != target_src:
		source = target_src
		armed = false
		flight_pause = false
		rth_active = false
		rth_phase = "IDLE"
		_reset_rc2_arm_state()
	_toast("CONTROLE: " + ("DJI RC 2" if source == "RC2" else "TECLADO"))
	sfx.play_event("ui_select")

func _on_env_audio_out_selected(audio_id: String) -> void:
	audio_out_pref = "default" if audio_id == "default" else "hdmi"
	op_env.audio_out = audio_out_pref
	sfx.configure_output(audio_out_pref)
	op_env.save_prefs()
	_toast("SAÍDA DE ÁUDIO: " + sfx.output_device_label)
	sfx.play_event("ui_select")

func _toggle_game_music() -> void:
	var on := sfx.toggle_music()
	op_env.music_enabled = on
	op_env.save_prefs()
	sfx.play_event("ui_select")
	_toast("MÚSICA GAME: LIGADA" if on else "MÚSICA GAME: DESLIGADA")

func _on_env_music_selected(enabled: bool) -> void:
	sfx.set_music_enabled(enabled)
	op_env.music_enabled = sfx.music_enabled
	op_env.save_prefs()
	sfx.play_event("ui_select")
	_toast("MÚSICA GAME: LIGADA" if sfx.music_enabled else "MÚSICA GAME: DESLIGADA")

func _on_env_refresh_screens() -> void:
	var pres := op_env.apply_presentation(_sun, get_viewport())
	var screens := op_env.list_screens()
	if bool(pres.get("recovered", false)):
		_toast(str(pres.get("reason", "Monitor recuperado para Monitor 1")))
	else:
		_toast("%d MONITOR(ES) DETECTADO(S)" % screens.size())
	sfx.play_event("ui_select")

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
	quick_menu_progress = float(rc2.get("quick_menu_progress", 0.0))

	var seq_keys := [
		"flight_mode_seq", "flight_pause_seq", "rth_seq", "record_seq", "photo_seq",
		"gimbal_preset_seq", "camera_seq", "hud_seq", "zoom_reset_seq", "arm_seq",
		"reset_seq", "csc_seq", "set_home_seq", "camera_mode_seq", "photo_interval_seq",
		"scenario_seq", "wind_seq", "gnss_seq", "apas_seq", "failsafe_seq",
		"signal_loss_seq", "battery_seq", "quick_menu_seq", "shutter_seq",
		"create_room_seq", "c1_seq", "c2_seq",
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

	if game_ui.is_modal_open():
		var room_modal := false
		for rkey in ["quick_menu_seq", "c2_seq", "create_room_seq"]:
			var rval := int(rc2.get(rkey, 0))
			if rval != int(_seen_seqs.get(rkey, 0)):
				_seen_seqs[rkey] = rval
				room_modal = true
		if room_modal:
			_trigger_create_or_announce_room()
		var confirm_modal := false
		for ckey in ["shutter_seq", "csc_seq", "arm_seq"]:
			var cval := int(rc2.get(ckey, 0))
			if cval != int(_seen_seqs.get(ckey, 0)):
				_seen_seqs[ckey] = cval
				confirm_modal = true
		if confirm_modal:
			game_ui.confirm_rc2_current()
		for k in seq_keys:
			_seen_seqs[k] = int(rc2.get(k, 0))
		return

	if int(rc2.get("quick_menu_seq", 0)) != int(_seen_seqs.get("quick_menu_seq", 0)):
		_seen_seqs["quick_menu_seq"] = int(rc2.get("quick_menu_seq", 0))
		_toggle_rc2_menu()

	if rc2_menu.is_open() or _rc2_dial_cooldown > 0.0:
		if rc2_menu.is_open() and int(rc2.get("shutter_seq", 0)) != int(_seen_seqs.get("shutter_seq", 0)):
			_seen_seqs["shutter_seq"] = int(rc2.get("shutter_seq", 0))
			rc2_menu.confirm_selected()
		for k in seq_keys:
			_seen_seqs[k] = int(rc2.get(k, 0))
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
		ops.set_wind_direction(float(rc2.get("wind_dir_deg", 45.0)))
		if rc2.get("wind_speed_ms") != null:
			var ws := float(rc2.get("wind_speed_ms", 0.0))
			ops.set_wind_speed_custom(ws)
			_toast("VENTO: %.1f m/s" % ws)
		else:
			var wl := clampi(int(rc2.get("wind_level", 0)), 0, 3)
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

	if int(rc2.get("create_room_seq", 0)) != int(_seen_seqs.get("create_room_seq", 0)):
		_seen_seqs["create_room_seq"] = int(rc2.get("create_room_seq", 0))
		_trigger_create_or_announce_room()

	_seen_seqs["c1_seq"] = int(rc2.get("c1_seq", 0))
	_seen_seqs["c2_seq"] = int(rc2.get("c2_seq", 0))

func _apply_world(world_id: String) -> bool:
	var res := world_loader.load_world(world_id)
	if not bool(res.get("ok", false)):
		_toast(str(res.get("error", "Falha ao carregar mundo")))
		return false
	current_world_id = str(res.get("world_id", world_id))
	scene_name = str(res.get("title", current_world_id))
	floor_y = float(res.get("floor_y", 0.25))
	spawn = res.get("home_pos", Vector3(0.0, floor_y, 0.0))
	home_pos = spawn
	velocity = Vector3.ZERO
	drone.position = spawn
	heading = 0.0
	drone.rotation.y = heading
	last_view = -1
	_flight_trail.clear()
	var obs_raw: Variant = res.get("obstacles", [])
	if obs_raw is Array:
		var typed_obs: Array[Dictionary] = []
		for o in obs_raw:
			if o is Dictionary:
				typed_obs.append(o)
		ops.obstacles = typed_obs
	else:
		ops.obstacles = []
	world_targets = _extract_typed_dicts(res.get("targets", []))
	world_plots = _extract_typed_dicts(res.get("plots", []))
	world_no_land_zones = _extract_typed_dicts(res.get("no_land_zones", []))
	world_loader.set_home_marker(home_pos)
	return true

func _extract_typed_dicts(raw_val: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if raw_val is Array:
		for item in raw_val:
			if item is Dictionary:
				out.append(item)
	return out

func _check_no_land_zone(pos: Vector3) -> String:
	for z in world_no_land_zones:
		var c: Vector3 = z.get("center", Vector3.ZERO)
		var r: float = float(z.get("radius", 0.0))
		if Vector2(pos.x - c.x, pos.z - c.z).length() <= r:
			return str(z.get("name", "Zona não pousável"))
	return ""

func _handle_academy_command(st: Dictionary, trigger_scenario: bool = true) -> String:
	var cmd_id: String = str(st.get("command_id", ""))
	var sess_id: String = str(st.get("session_id", ""))
	if not cmd_id.is_empty() and (cmd_id == _applied_command_id or _completed_command_ids.has(cmd_id)):
		return "duplicate"
	if trigger_scenario and (armed or airborne):
		_deferred_academy_state = st.duplicate(true)
		academy_session_state = "deferred"
		academy.send_ack(sess_id, cmd_id, "deferred", "Aeronave armada ou em voo")
		_toast("TROCA PENDENTE (DEFERRED) — POUSE E DESARME PARA APLICAR")
		return "deferred"
	var target_world: String = str(st.get("world_id", ""))
	if not target_world.is_empty() and target_world != current_world_id and not world_loader.custom_scene_locked:
		if not _apply_world(target_world):
			academy_session_state = "failed"
			academy.send_ack(sess_id, cmd_id, "rejected", "Mundo indisponível: " + target_world)
			return "rejected"
	_applied_command_id = cmd_id
	if not cmd_id.is_empty():
		_completed_command_ids[cmd_id] = true
	_deferred_academy_state = {}
	_session_running_sent = false
	_session_result_sent = false
	_last_photo_evidence = []
	_apply_academy_state(st, trigger_scenario)
	academy_session_state = "ready"
	academy.send_ack(current_session_id, cmd_id, "loaded", current_world_id)
	return "loaded"

func _assist_profile_tag() -> String:
	var m_tag: String = str(mode_names[mode]).to_lower()
	return "%s_%s" % [m_tag, "gnss" if ops.gnss_enabled else "atti"]

func _emit_session_result(final_state: String) -> void:
	if _session_result_sent or current_session_id.is_empty():
		return
	_session_result_sent = true
	academy_session_state = final_state
	var ev_copy: Array[Dictionary] = []
	for item in _last_photo_evidence:
		ev_copy.append(item)
	var payload := {
		"session_id": current_session_id,
		"contract_version": 2,
		"rubric_version": "sim-v1",
		"flight_time_s": snappedf(ops.flight_time_s, 0.01),
		"collisions": ops.collisions,
		"max_dist_m": snappedf(ops.max_dist_m, 0.01),
		"max_alt_m": snappedf(ops.max_alt_m, 0.01),
		"photo_count": photo_count,
		"final_state": final_state,
		"experience_id": current_experience_id,
		"assist_profile": _assist_profile_tag(),
		"objectives": {},
		"evidence": ev_copy,
	}
	if mission_rt.active:
		payload["score"] = mission_rt.score
		payload["medal"] = mission_rt.medal
		payload["objectives"] = {
			"completed": mission_rt.completed_ids.keys(),
			"done_count": mission_rt.completed_ids.size(),
			"total_count": mission_rt.objectives.size(),
		}
	elif game.active:
		payload["score"] = game.score
		payload["medal"] = game.medal
		payload["objectives"] = {
			"checkpoints_done": game.next_cp,
			"checkpoints_total": game.checkpoints.size(),
		}
	academy.send_result(payload)

func _apply_academy_state(st: Dictionary, trigger_scenario: bool = true) -> void:
	academy_mode = str(st.get("operation_mode", ""))
	academy_mode_label = str(st.get("operation_mode_label", "LOCAL"))
	academy_mission_title = str(st.get("mission_title", ""))
	academy_course = str(st.get("course_title", ""))
	academy_student = str(st.get("student_alias", ""))
	if not academy_student.is_empty():
		game.apply_academy_student(academy_student)
	local_game_mode = false
	_local_mission_run = false
	current_experience_id = str(st.get("experience_id", ""))
	current_session_id = str(st.get("session_id", ""))
	var limit_s: float = float(st.get("game_time_limit_s", 120.0))
	if mission_rt.configure_for_experience(current_experience_id, academy_mode, limit_s):
		game.set_active(false)
		game.phase = "PLAYING"
	else:
		mission_rt.set_inactive()
		game.configure_for_experience(current_experience_id, academy_mode, limit_s)
		if not game.active:
			game_ui.close_all()
	_apply_avatar_visuals()
	if trigger_scenario:
		var scen: String = str(st.get("scenario", ""))
		if scen in OpsSystems.SCENARIO_ORDER:
			_apply_scenario(scen)
			var exp_def: Dictionary = game.get_experience_def(current_experience_id)
			if exp_def.has("environment") and exp_def["environment"] is Dictionary:
				var env_cfg: Dictionary = exp_def["environment"]
				if env_cfg.has("wind_level"):
					var wl := clampi(int(env_cfg.get("wind_level", 0)), 0, OpsSystems.WIND_SPEEDS.size() - 1)
					ops.configure_wind(OpsSystems.WIND_PROFILES[wl])
				if env_cfg.has("gnss_enabled"):
					ops.gnss_enabled = bool(env_cfg.get("gnss_enabled", true))
			if game.active:
				game.reset_run()
			if mission_rt.active:
				mission_rt.reset_run()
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
			var wl := clampi(int(cmd.get("value", 0)), 0, OpsSystems.WIND_SPEEDS.size() - 1)
			ops.configure_wind(OpsSystems.WIND_PROFILES[wl])
			sfx.play_event("copilot_radio")
			_toast("CO-PILOT VENTO: %s (%.0f m/s)" % [OpsSystems.WIND_LABELS[ops.wind_level], OpsSystems.WIND_SPEEDS[ops.wind_level]])
		"wind_speed":
			var ws := float(cmd.get("value", 0.0))
			ops.set_wind_speed_custom(ws)
			sfx.play_event("copilot_radio")
			_toast("CO-PILOT VENTO: %.1f m/s" % ws)
		"clear_trail":
			_flight_trail.clear()
			sfx.play_event("copilot_radio")
			_toast("CO-PILOT: RASTRO LIMPO")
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

func _trigger_create_or_announce_room() -> void:
	if mp.in_room:
		if not mp.room_code.is_empty():
			DisplayServer.clipboard_set(mp.room_code)
		sfx.play_event("ui_select")
		_toast("SALA ATIVA • CÓDIGO: %s (copiado)" % mp.room_code)
		status_toast_timer = 5.0
		return
	_on_mp_create_room(mp.server_url)
	_toast("CRIANDO SALA ONLINE...")
	status_toast_timer = 4.0

func _on_mp_create_room(srv_url: String) -> void:
	if mp.in_room and mp.normalize_url(srv_url) == mp.server_url:
		_trigger_create_or_announce_room()
		return
	mp.create_room(srv_url, game.player_name, game.avatar_id, current_world_id)
	sfx.play_event("ui_select")

func _on_mp_join_room(srv_url: String, code: String) -> void:
	mp.join_room(srv_url, code, game.player_name, game.avatar_id)
	sfx.play_event("ui_select")

func _on_mp_leave_room() -> void:
	mp.leave_room()
	_clear_remote_drones()
	sfx.play_event("ui_back")
	_toast("SAIU DA SALA MULTIPLAYER")

func _on_mp_room_joined(room_code_str: String, _pid: String, wid: String, created_by_me: bool) -> void:
	if not wid.is_empty() and wid != current_world_id and not armed and not airborne and not world_loader.custom_scene_locked:
		_apply_world(wid)
		game.set_world_choice(wid)
	if created_by_me and not room_code_str.is_empty():
		DisplayServer.clipboard_set(room_code_str)
	sfx.play_event("game_start")
	var role_lbl := "CRIADA" if created_by_me else "CONECTADA"
	_toast("SALA %s %s • CÓDIGO: %s" % [room_code_str, role_lbl, room_code_str])
	if created_by_me:
		status_toast_timer = 5.0

func _on_mp_room_left() -> void:
	_clear_remote_drones()

func _on_mp_room_error(msg: String) -> void:
	sfx.play_event("warn_beep")
	_toast("SALA: " + msg)

func _clear_remote_drones() -> void:
	for pid in _remote_drones.keys():
		var entry: Dictionary = _remote_drones[pid]
		var rnode: Node3D = entry.get("root")
		if is_instance_valid(rnode):
			if rnode.get_parent() == _remote_drones_root:
				_remote_drones_root.remove_child(rnode)
			rnode.queue_free()
	_remote_drones.clear()

func _on_mp_peers_updated(peers: Array) -> void:
	var seen_ids: Dictionary = {}
	for p_raw in peers:
		if not (p_raw is Dictionary):
			continue
		var p: Dictionary = p_raw
		var pid := str(p.get("player_id", ""))
		if pid.is_empty():
			continue
		seen_ids[pid] = true
		var p_pos := Vector3(float(p.get("pos_x", 0.0)), floor_y + float(p.get("alt_m", 0.0)), float(p.get("pos_z", 0.0)))
		var p_rot := deg_to_rad(-float(p.get("heading_deg", 0.0)))
		if not _remote_drones.has(pid):
			var col := Color.from_string(str(p.get("color", "#22c55e")), Color("22c55e"))
			var built := visuals.build_remote_drone(_remote_drones_root, col, str(p.get("player_name", pid)))
			var rnode: Node3D = built["root"]
			rnode.position = p_pos
			rnode.rotation.y = p_rot
			_remote_drones[pid] = {
				"root": rnode,
				"rotors": built["rotors"],
				"target_pos": p_pos,
				"target_rot": p_rot,
				"armed": bool(p.get("armed", false)) or bool(p.get("airborne", false)),
			}
		else:
			var entry: Dictionary = _remote_drones[pid]
			entry["target_pos"] = p_pos
			entry["target_rot"] = p_rot
			entry["armed"] = bool(p.get("armed", false)) or bool(p.get("airborne", false))
	var to_remove: Array[String] = []
	for existing_id in _remote_drones.keys():
		if not seen_ids.has(existing_id):
			to_remove.append(str(existing_id))
	for rem_id in to_remove:
		var old_entry: Dictionary = _remote_drones[rem_id]
		var old_node: Node3D = old_entry.get("root")
		if is_instance_valid(old_node):
			if old_node.get_parent() == _remote_drones_root:
				_remote_drones_root.remove_child(old_node)
			old_node.queue_free()
		_remote_drones.erase(rem_id)

func _update_remote_drones(dt: float) -> void:
	for pid in _remote_drones.keys():
		var entry: Dictionary = _remote_drones[pid]
		var rnode: Node3D = entry.get("root")
		if not is_instance_valid(rnode):
			continue
		rnode.position = rnode.position.lerp(entry.get("target_pos", Vector3.ZERO), minf(dt * 12.0, 1.0))
		rnode.rotation.y = lerp_angle(rnode.rotation.y, float(entry.get("target_rot", 0.0)), minf(dt * 12.0, 1.0))
		if bool(entry.get("armed", false)):
			var r_list: Array = entry.get("rotors", [])
			for i in range(r_list.size()):
				var rot_node: Node3D = r_list[i]
				if is_instance_valid(rot_node):
					rot_node.rotate_y(dt * 57.0 * (1.0 if i % 2 == 0 else -1.0))

func _build_remote_peers_hud() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in mp.peers:
		out.append(p.duplicate(true))
	return out

func _sync_academy() -> void:
	academy_online = academy.online
	if not academy_online or academy.state.is_empty():
		return
	var cmd_id := academy.command_id
	var has_new_cmd := (not cmd_id.is_empty() and cmd_id != _seen_command_id) or (cmd_id.is_empty() and academy.command_seq != _last_academy_seq)
	if has_new_cmd:
		var first_sync := (_last_academy_seq == -1)
		_last_academy_seq = academy.command_seq
		_seen_command_id = cmd_id
		if first_sync and local_game_mode:
			academy_mode = str(academy.state.get("operation_mode", ""))
			academy_mode_label = str(academy.state.get("operation_mode_label", "LOCAL"))
			academy_mission_title = str(academy.state.get("mission_title", ""))
			academy_course = str(academy.state.get("course_title", ""))
			academy_student = str(academy.state.get("student_alias", ""))
			if not academy_student.is_empty():
				game.apply_academy_student(academy_student)
		else:
			var should_apply := (not first_sync) or (str(academy.state.get("operation_mode", "")) == "demo") or (academy.command_seq > 0) or (str(academy.state.get("scenario", "LIVRE")) != "LIVRE") or (str(academy.state.get("world_id", "LEGACY")) != "LEGACY")
			_handle_academy_command(academy.state, should_apply)
	if academy.copilot_seq != _last_copilot_seq:
		var first_cp := (_last_copilot_seq == -1)
		_last_copilot_seq = academy.copilot_seq
		if not first_cp and academy.copilot_seq > 0:
			_apply_copilot_cmd(academy.copilot_cmd)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if not _is_window_focused():
		return
	if game_ui.is_text_editing():
		if event.physical_keycode == KEY_ESCAPE:
			game_ui.blur_text_input()
		return
	if event.physical_keycode == KEY_F8:
		_toggle_env_ui()
		return
	if event.physical_keycode == KEY_F9:
		_toggle_rc2_menu()
		return
	if rc2_menu.is_open():
		match event.physical_keycode:
			KEY_ESCAPE:
				rc2_menu.close()
			KEY_LEFT, KEY_A:
				rc2_menu.move_cursor(-1, 0)
			KEY_RIGHT, KEY_D:
				rc2_menu.move_cursor(1, 0)
			KEY_UP, KEY_W:
				rc2_menu.move_cursor(0, -1)
			KEY_DOWN, KEY_S:
				rc2_menu.move_cursor(0, 1)
			KEY_ENTER, KEY_KP_ENTER:
				rc2_menu.confirm_selected()
			KEY_F1:
				hud.details = not hud.details
		return
	if env_ui.is_open():
		if event.physical_keycode == KEY_ESCAPE:
			env_ui.close()
		elif event.physical_keycode == KEY_F1:
			hud.details = not hud.details
		return
	if game_ui.is_modal_open():
		match event.physical_keycode:
			KEY_ENTER, KEY_KP_ENTER:
				game_ui.trigger_primary_action()
			KEY_F4:
				_on_game_menu_toggled()
			KEY_F5:
				_on_game_hall_toggled()
			KEY_F6:
				_execute_action("cycle_audio_out")
			KEY_F10:
				_trigger_create_or_announce_room()
			KEY_L:
				if event.shift_pressed:
					_toggle_game_music()
				else:
					_execute_action("toggle_sound")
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
				_reset_rc2_arm_state()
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
		KEY_F6: _execute_action("cycle_audio_out")
		KEY_F7: _cycle_world_local()
		KEY_F10: _trigger_create_or_announce_room()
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
		KEY_L:
			if event.shift_pressed:
				_toggle_game_music()
			else:
				_execute_action("toggle_sound")
		KEY_R: _reset_drone()
		KEY_ESCAPE:
			if game.active or mission_rt.active:
				_on_game_menu_toggled()
			else:
				get_tree().quit()

func _input_axes() -> Vector4:
	if source == "RC2":
		if rc2_menu.is_open() or game_ui.is_modal_open():
			return Vector4.ZERO
		return rc.axes if rc.fresh() else Vector4.ZERO
	if not _is_window_focused() or game_ui.is_modal_open() or env_ui.is_open() or rc2_menu.is_open() or game_ui.is_text_editing():
		return Vector4.ZERO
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

	_rc2_dial_cooldown = maxf(0.0, _rc2_dial_cooldown - dt)
	var modal_open := game_ui.is_modal_open()
	if _was_modal_open and not modal_open:
		_rc2_dial_cooldown = 0.45
	_was_modal_open = modal_open
	var quick_open := rc2_menu.is_open()
	var win_focused := _is_window_focused()
	var ctrl_state := op_env.evaluate_control_state(
		source,
		rc.fresh(),
		rc.bridge_online,
		rc.valid,
		win_focused,
		modal_open,
		env_ui.is_open(),
		game_ui.is_text_editing(),
		quick_open
	)
	if modal_open and source == "RC2" and rc.fresh():
		game_ui.handle_rc2_nav(dt, rc.axes, rc.dials, true)
	elif quick_open and source == "RC2" and rc.fresh():
		rc2_menu.handle_rc2_input(dt, rc.axes, rc.dials, true)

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
		world_loader.update_windsock(ops.current_wind)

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

		if bool(ctrl_state.get("failsafe_disarm", false)):
			var fs_reason := str(ctrl_state.get("failsafe_reason", ""))
			if not _was_failsafe:
				if armed or airborne or rth_active:
					if fs_reason == "KEYBOARD_FOCUS_LOST":
						_toast("FOCO PERDIDO (TECLADO) — FAILSAFE ACIONADO")
					elif fs_reason == "BRIDGE_OFFLINE":
						_toast("BRIDGE OFFLINE — FAILSAFE ACIONADO")
					else:
						_toast("SINAL RC 2 PERDIDO — FAILSAFE ACIONADO")
				_was_failsafe = true
			armed = false
			flight_pause = false
			_reset_rc2_arm_state()
			if rth_active:
				_cancel_rth("RTH INTERROMPIDO (FAILSAFE)")
		else:
			if _was_failsafe and source == "RC2" and rc.fresh():
				_toast("RC 2 RECONECTADO — STICK ↑ OU CSC P/ ARMAR")
			_was_failsafe = false

		if bool(ctrl_state.get("allow_rc2_control", false)) and not ops.battery_empty:
			var ax := rc.axes
			var others_centered := absf(ax.x) < 0.35 and absf(ax.y) < 0.35 and absf(ax.w) < 0.35
			if absf(ax.x) < 0.25 and absf(ax.y) < 0.25 and absf(ax.z) < 0.25 and absf(ax.w) < 0.25:
				_rc2_neutral_seen = true
			if not armed and not airborne and _rc2_neutral_seen and ax.z >= 0.70 and others_centered:
				_rc2_takeoff_hold_t += dt
				_rc2_disarm_hold_t = 0.0
				rc2_arm_progress = clampf(_rc2_takeoff_hold_t / 0.45, 0.0, 1.0)
				rc2_arm_hint = "ARMANDO / DECOLANDO..."
				if _rc2_takeoff_hold_t >= 0.45:
					armed = true
					flight_pause = false
					_rc2_takeoff_hold_t = 0.0
					rc2_arm_progress = 0.0
					rc2_arm_hint = ""
					sfx.play_event("arm")
					_toast("MOTORES ARMADOS — DECOLANDO (RC 2)")
			elif armed and not airborne and ax.z <= -0.78 and others_centered:
				_rc2_disarm_hold_t += dt
				_rc2_takeoff_hold_t = 0.0
				rc2_arm_progress = clampf(_rc2_disarm_hold_t / 1.1, 0.0, 1.0)
				rc2_arm_hint = "DESARMANDO MOTORES..."
				if _rc2_disarm_hold_t >= 1.1:
					armed = false
					flight_pause = false
					rth_active = false
					rth_phase = "IDLE"
					_reset_rc2_arm_state()
					sfx.play_event("disarm")
					_toast("MOTORES DESARMADOS (RC 2)")
			else:
				_rc2_takeoff_hold_t = 0.0
				_rc2_disarm_hold_t = 0.0
				rc2_arm_progress = 0.0
				rc2_arm_hint = ""
		else:
			_rc2_takeoff_hold_t = 0.0
			_rc2_disarm_hold_t = 0.0
			rc2_arm_progress = 0.0
			rc2_arm_hint = ""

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

		var dial_l: float = float(rc.dials.x) if bool(ctrl_state.get("allow_rc2_control", false)) else 0.0
		var dial_r: float = float(rc.dials.y) if bool(ctrl_state.get("allow_rc2_control", false)) else 0.0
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
		var key_cam_allowed := bool(ctrl_state.get("allow_keyboard_camera", false))
		var key_gimbal := (float(Input.is_physical_key_pressed(KEY_BRACKETRIGHT)) - float(Input.is_physical_key_pressed(KEY_BRACKETLEFT))) if key_cam_allowed else 0.0
		var key_zoom := (float(Input.is_physical_key_pressed(KEY_EQUAL)) - float(Input.is_physical_key_pressed(KEY_MINUS))) if key_cam_allowed else 0.0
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
			elif mission_rt.active:
				game.collisions_in_run += 1
			armed = false
			rth_active = false
			rth_phase = "IDLE"
			flight_pause = false
			velocity = Vector3(0.0, -1.5, 0.0)
			_toast("COLISÃO COM %s! (R p/ reiniciar)" % str(prox.get("collision_name", "OBSTÁCULO")))

		if mission_rt.active:
			onboard_cam.sync_pose(drone.position, heading, gimbal_deg, zoom_factor)
			var mev := mission_rt.step(dt, drone.position, airborne, onboard_cam.cam, world_targets, ops.obstacles)
			var m_event: String = str(mev.get("event", ""))
			if m_event == "START":
				sfx.play_event("game_start")
			elif m_event == "TICK":
				var m_sec := int(mev.get("sec", 10))
				sfx.play_event("countdown_tick", 1.15 if m_sec <= 3 else 1.0)
			elif m_event == "OBJECTIVE":
				sfx.play_event("all_rings_done" if bool(mev.get("all_done", false)) else "checkpoint")
				_toast("ALVO LOCALIZADO: %s (+%d PTS)" % [str(mev.get("target_id", "")), int(mev.get("points", 0))])
			elif m_event == "TIMEOUT":
				if _local_mission_run:
					var m_rec := game.record_external_mission(mission_rt.get_snapshot(), "TIMEOUT", current_world_id)
					sfx.play_event("new_record" if bool(m_rec.get("is_new_record", false)) else "timeout")
					if airborne:
						flight_pause = true
				else:
					sfx.play_event("medal")
				_toast("TEMPO ESGOTADO • MEDALHA %s • %d PTS" % [mission_rt.medal, mission_rt.score])
				_emit_session_result("timed_out")
		elif game.active:
			var gev := game.step(dt, drone.position, airborne)
			var g_event: String = str(gev.get("event", ""))
			if g_event == "START":
				sfx.play_event("game_start")
			elif g_event == "TICK":
				var g_sec := int(gev.get("sec", 10))
				sfx.play_event("countdown_tick", 1.15 if g_sec <= 3 else 1.0)
			elif g_event == "CHECKPOINT":
				var all_done_cp := bool(gev.get("all_done", false))
				var st_val := int(gev.get("streak", 1))
				if all_done_cp:
					sfx.play_event("all_rings_done")
				else:
					sfx.play_event("checkpoint", pow(1.059463, minf(float(st_val - 1), 6.0)))
				var gained_pts := int(gev.get("points", 150))
				var st_tag := " • STREAK x%d!" % st_val if st_val >= 2 else ""
				var suffix := "POUSE NO HOME PAD!" if all_done_cp else "SIGA PARA O PRÓXIMO ANEL"
				_toast("CHECKPOINT %d/%d (+%d PTS%s) • %s" % [int(gev.get("cp", 0)), int(gev.get("total", 5)), gained_pts, st_tag, suffix])
			elif g_event == "TIMEOUT":
				var is_rec := bool(gev.get("is_new_record", false))
				sfx.play_event("new_record" if is_rec else "timeout")
				if airborne and local_game_mode:
					flight_pause = true
				_toast("TEMPO ESGOTADO • PONTUAÇÃO ENCERRADA • POUSE EM SEGURANÇA (MEDALHA %s • %d PTS)" % [game.medal, game.score])
				_emit_session_result("timed_out")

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
		if not was_airborne and airborne and not _session_running_sent and not current_session_id.is_empty():
			_session_running_sent = true
			academy_session_state = "running"
			academy.send_ack(current_session_id, _applied_command_id, "running", current_world_id)

		if was_airborne and not airborne:
			sfx.play_event("touchdown")
			var summary := ops.build_debrief(dist_home, absf(prev_vel_y))
			var should_complete_result := false
			if mission_rt.active:
				var m_summary := mission_rt.on_landing(dist_home, absf(prev_vel_y))
				if not m_summary.is_empty():
					summary = m_summary
					ops.debrief_text = m_summary
					armed = false
					rth_active = false
					rth_phase = "IDLE"
					if _local_mission_run:
						var m_rec2 := game.record_external_mission(mission_rt.get_snapshot(), "VICTORY", current_world_id)
						sfx.play_event("new_record" if bool(m_rec2.get("is_new_record", false)) else "medal")
					else:
						sfx.play_event("medal")
					should_complete_result = true
			elif game.active:
				var g_summary := game.on_landing(dist_home, absf(prev_vel_y))
				if not g_summary.is_empty():
					summary = g_summary
					ops.debrief_text = g_summary
					armed = false
					rth_active = false
					rth_phase = "IDLE"
					var is_new_rec := bool(game.last_record_result.get("is_new_record", false))
					sfx.play_event("new_record" if is_new_rec else "medal")
					should_complete_result = true
			elif academy_mode == "course":
				summary = "CURSO • %s • Fotos: %d" % [summary, photo_count]
				ops.debrief_text = summary
				should_complete_result = true
			elif not current_session_id.is_empty():
				should_complete_result = true
			var nlz := _check_no_land_zone(drone.position)
			if not nlz.is_empty():
				summary = "ATENÇÃO: POUSO EM ZONA NÃO POUSÁVEL (%s)! • %s" % [nlz, summary]
				ops.debrief_text = summary
			_toast(summary)
			if should_complete_result:
				_emit_session_result("completed")
			if ops.critical_autoland:
				armed = false
				ops.critical_autoland = false
		if not armed and not airborne and not _deferred_academy_state.is_empty():
			var pending := _deferred_academy_state.duplicate(true)
			_deferred_academy_state = {}
			_handle_academy_command(pending, true)
	else:
		last_input = Vector4.ZERO

	var tilt_x := 0.0 if (modal_open or flight_pause or rth_active) else a.x
	var tilt_y := 0.0 if (modal_open or flight_pause or rth_active) else a.y
	body.rotation.z = lerpf(body.rotation.z, -tilt_x * 0.22, minf(dt * 5, 1))
	body.rotation.x = lerpf(body.rotation.x, -tilt_y * 0.22, minf(dt * 5, 1))
	visuals.animate_rotors(dt, (armed or airborne) and not modal_open)
	_update_remote_drones(dt)
	_update_camera(dt)

	var views := ["EXTERNA", "FPV", "VLOS", "ORBITAL"]
	var age := "—" if rc.last_fresh < 0 else "%d ms" % (Time.get_ticks_msec() - rc.last_fresh)
	var max_obs_rth := ops.max_obstacle_height_along_path(drone.position, home_pos)
	var g_snap: Dictionary = game.get_snapshot(drone.position, home_pos)
	var m_snap: Dictionary = mission_rt.get_snapshot()
	if game.active:
		var t_world: Vector3 = g_snap.get("target_world_pos", home_pos)
		g_snap["target_in_front"] = not camera.is_position_behind(t_world)
		g_snap["target_screen_pos"] = camera.unproject_position(t_world)
		if int(g_snap.get("next_cp", 0)) >= int(g_snap.get("total_cp", 5)):
			g_snap["target_label"] = "HOME PAD · %.0fm" % float(g_snap.get("next_cp_dist", 0.0))
		else:
			g_snap["target_label"] = "ANEL %d · %.0fm" % [int(g_snap.get("next_cp", 0)) + 1, float(g_snap.get("next_cp_dist", 0.0))]

	modal_open = game_ui.is_modal_open()
	var env_snap := op_env.get_snapshot()
	var snap := {
		"scene": scene_name,
		"world_id": current_world_id,
		"world_revision": world_loader.current_revision,
		"experience_id": current_experience_id,
		"session_id": current_session_id,
		"deferred_pending": not _deferred_academy_state.is_empty(),
		"source": source,
		"mode": mode_names[mode],
		"camera": views[view],
		"armed": armed,
		"airborne": airborne,
		"fresh": rc.fresh(),
		"valid": rc.valid,
		"rc_bridge_online": rc.bridge_online,
		"rc_link_reason": str(ctrl_state.get("rc_link_reason", "OK")),
		"window_focused": win_focused,
		"parallel_active": bool(ctrl_state.get("parallel_active", false)),
		"env_open": env_ui.is_open(),
		"rc2_menu_open": rc2_menu.is_open(),
		"quick_menu_progress": quick_menu_progress,
		"frame_time_ms": _frame_time_ms,
		"op_env": env_snap,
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
		"music_enabled": sfx.music_enabled,
		"audio_output": sfx.output_device_label,
		"stick_mode": stick_mode,
		"dial_trigger_mode": dial_trigger_mode,
		"c1_action": c1_action,
		"c2_action": c2_action,
		"csc_progress": csc_progress,
		"rc2_arm_progress": rc2_arm_progress,
		"rc2_arm_hint": rc2_arm_hint,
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
		"world_plots": world_plots,
		"world_no_land_zones": world_no_land_zones,
		"world_targets": world_targets,
		"flight_trail": _flight_trail,
		"game_checkpoints": game.checkpoints,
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
		"mission": m_snap,
		"game_modal_open": modal_open,
		"mp": mp.get_snapshot(),
		"remote_peers": _build_remote_peers_hud(),
	}
	sfx.update_flight((armed or airborne) and not modal_open, airborne, velocity.length(), ops.wind_speed_ms, mode, velocity.y, camera.position.distance_to(drone.position))
	sfx.update_alerts(dt, rth_active, ops.smart_rth_countdown > 0.0, ops.critical_autoland or ops.signal_pct <= 0.5)
	var is_game_ctx := local_game_mode or game.active or mission_rt.active or modal_open or (game.phase == "LOBBY" or game.phase == "RESULTS")
	var countdown_urgent := false
	if mission_rt.active and mission_rt.started and not mission_rt.finished and mission_rt.time_limit_s > 0.0 and mission_rt.time_left_s <= 10.0:
		countdown_urgent = true
	elif game.active and game.started and not game.finished and not game.unlimited_time and game.time_left_s <= 10.0:
		countdown_urgent = true
	sfx.update_bgm(dt, is_game_ctx, modal_open, airborne, armed, countdown_urgent)
	var tel_payload := {
		"contract_version": 2,
		"player_name": game.player_name,
		"avatar_id": game.avatar_id,
		"world_id": current_world_id,
		"world_revision": world_loader.current_revision,
		"experience_id": current_experience_id,
		"session_id": current_session_id,
		"session_state": academy_session_state,
		"command_id": _applied_command_id,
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
		"window_focused": win_focused,
		"parallel_active": bool(ctrl_state.get("parallel_active", false)),
		"op_mode": op_env.op_mode,
		"debrief": ops.debrief_text,
		"game": g_snap,
		"mission": m_snap,
	}
	academy.send_telemetry(dt, tel_payload)
	mp.sync_telemetry(dt, tel_payload)
	hud.update_display(snap)
	touch_ui.update_state(snap)
	game_ui.update_state(snap)
	env_ui.update_state(snap)
	rc2_menu.update_state(snap)

func _update_camera(dt: float) -> void:
	var showcase := (game_ui.is_modal_open() and not airborne)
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
