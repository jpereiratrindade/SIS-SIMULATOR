extends RefCounted
## Operational environment, monitor/presentation preferences, and device-vs-focus control evaluation (FLIGHT-EXP01-A).

const DEFAULT_PREFS_PATH := "user://operation_env.json"

const OP_MODES := ["CONVENCIONAL", "PARALELA", "ESTACAO"]
const OP_MODE_LABELS := {
	"CONVENCIONAL": "Convencional",
	"PARALELA": "Paralela",
	"ESTACAO": "Estação dedicada",
}

const WINDOW_MODES := ["WINDOWED", "MAXIMIZED", "FULLSCREEN"]
const WINDOW_MODE_LABELS := {
	"WINDOWED": "Janela",
	"MAXIMIZED": "Maximizada",
	"FULLSCREEN": "Tela cheia",
}

const FPS_PRESETS := [30, 60, 90, 120, 0]
const QUALITY_PRESETS := ["BAIXA", "MEDIA", "ALTA"]
const QUALITY_LABELS := {
	"BAIXA": "Baixa",
	"MEDIA": "Média",
	"ALTA": "Alta",
}

var prefs_path: String = DEFAULT_PREFS_PATH
var op_mode: String = "PARALELA"
var screen_index: int = 0
var window_mode: String = "WINDOWED"
var max_fps: int = 60
var quality: String = "MEDIA"
var audio_out: String = "hdmi"
var music_enabled: bool = true

func configure_path(path: String) -> void:
	prefs_path = path if not path.is_empty() else DEFAULT_PREFS_PATH

func _sanitize_op_mode(raw: String) -> String:
	var val := raw.strip_edges().to_upper()
	return val if val in OP_MODES else "PARALELA"

func _sanitize_window_mode(raw: String) -> String:
	var val := raw.strip_edges().to_upper()
	return val if val in WINDOW_MODES else "WINDOWED"

func _sanitize_quality(raw: String) -> String:
	var val := raw.strip_edges().to_upper()
	match val:
		"LOW":
			val = "BAIXA"
		"MEDIUM":
			val = "MEDIA"
		"HIGH":
			val = "ALTA"
	return val if val in QUALITY_PRESETS else "MEDIA"

func _sanitize_audio_out(raw: String) -> String:
	var val := raw.strip_edges().to_lower()
	return "default" if val == "default" else "hdmi"

func _sanitize_fps(raw_fps: int) -> int:
	if raw_fps <= 0:
		return 0
	return clampi(raw_fps, 15, 240)

func load_prefs() -> void:
	if not FileAccess.file_exists(prefs_path):
		return
	var raw_txt := FileAccess.get_file_as_string(prefs_path)
	var parsed: Variant = JSON.parse_string(raw_txt)
	if not (parsed is Dictionary):
		return
	var d: Dictionary = parsed
	if d.has("op_mode"):
		op_mode = _sanitize_op_mode(str(d.get("op_mode", "PARALELA")))
	if d.has("screen_index"):
		screen_index = maxi(0, int(d.get("screen_index", 0)))
	if d.has("window_mode"):
		window_mode = _sanitize_window_mode(str(d.get("window_mode", "WINDOWED")))
	if d.has("max_fps"):
		max_fps = _sanitize_fps(int(d.get("max_fps", 60)))
	if d.has("quality"):
		quality = _sanitize_quality(str(d.get("quality", "MEDIA")))
	if d.has("audio_out"):
		audio_out = _sanitize_audio_out(str(d.get("audio_out", "hdmi")))
	if d.has("music_enabled"):
		music_enabled = bool(d.get("music_enabled", true))

func save_prefs() -> void:
	var payload := {
		"version": 1,
		"op_mode": op_mode,
		"screen_index": screen_index,
		"window_mode": window_mode,
		"max_fps": max_fps,
		"quality": quality,
		"audio_out": audio_out,
		"music_enabled": music_enabled,
	}
	var f := FileAccess.open(prefs_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "\t"))
		f.close()

func apply_cli_overrides(cli: Dictionary) -> void:
	if cli.is_empty():
		return
	if cli.has("op_mode"):
		op_mode = _sanitize_op_mode(str(cli["op_mode"]))
		if op_mode == "ESTACAO" and not cli.has("window_mode"):
			window_mode = "FULLSCREEN"
	if cli.has("screen_index"):
		screen_index = maxi(0, int(cli["screen_index"]))
	if cli.has("window_mode"):
		window_mode = _sanitize_window_mode(str(cli["window_mode"]))
	if cli.has("max_fps"):
		max_fps = _sanitize_fps(int(cli["max_fps"]))
	if cli.has("quality"):
		quality = _sanitize_quality(str(cli["quality"]))
	if cli.has("audio_out"):
		audio_out = _sanitize_audio_out(str(cli["audio_out"]))

func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"

func is_wayland() -> bool:
	if DisplayServer.get_name().to_lower().contains("wayland"):
		return true
	return OS.get_environment("XDG_SESSION_TYPE").strip_edges().to_lower() == "wayland"

func get_display_server_label() -> String:
	if is_headless():
		return "Headless"
	if is_wayland():
		return "Wayland"
	return "X11 / " + DisplayServer.get_name()

func list_screens() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if is_headless():
		out.append({
			"index": 0,
			"number": 1,
			"size": Vector2i(1280, 720),
			"pos": Vector2i.ZERO,
			"refresh_hz": 60.0,
			"label": "Monitor 1 (1280x720)",
		})
		return out
	var count := maxi(1, DisplayServer.get_screen_count())
	for i in range(count):
		var sz := DisplayServer.screen_get_size(i)
		var pos := DisplayServer.screen_get_position(i)
		var hz := DisplayServer.screen_get_refresh_rate(i)
		out.append({
			"index": i,
			"number": i + 1,
			"size": sz,
			"pos": pos,
			"refresh_hz": hz,
			"label": "Monitor %d (%dx%d)" % [i + 1, sz.x, sz.y],
		})
	return out

func resolve_valid_screen(desired_idx: int, screen_count: int) -> Dictionary:
	if screen_count <= 0:
		return {
			"index": 0,
			"recovered": desired_idx != 0,
			"reason": "Nenhum monitor ativo reportado; usando Monitor 1",
		}
	if desired_idx < 0 or desired_idx >= screen_count:
		return {
			"index": 0,
			"recovered": true,
			"reason": "Monitor %d indisponível — recuperado para Monitor 1" % (desired_idx + 1),
		}
	return {
		"index": desired_idx,
		"recovered": false,
		"reason": "",
	}

func apply_presentation(sun: DirectionalLight3D, viewport: Viewport) -> Dictionary:
	Engine.max_fps = _sanitize_fps(max_fps)

	if sun != null:
		sun.shadow_enabled = (quality != "BAIXA")

	if viewport != null:
		viewport.scaling_3d_scale = 0.85 if quality == "BAIXA" else 1.0
		viewport.msaa_3d = Viewport.MSAA_2X if quality == "ALTA" else Viewport.MSAA_DISABLED

	if is_headless():
		return {"screen_index": screen_index, "recovered": false, "reason": ""}

	var count := DisplayServer.get_screen_count()
	var resolved := resolve_valid_screen(screen_index, count)
	var valid_idx := int(resolved["index"])
	var recovered := bool(resolved["recovered"])
	var reason := str(resolved["reason"])
	if recovered:
		screen_index = valid_idx

	var wayland := is_wayland()
	if window_mode == "FULLSCREEN":
		DisplayServer.window_set_current_screen(valid_idx)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif window_mode == "MAXIMIZED":
		if not wayland:
			DisplayServer.window_set_current_screen(valid_idx)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		if not wayland:
			DisplayServer.window_set_current_screen(valid_idx)

	return {
		"screen_index": valid_idx,
		"recovered": recovered,
		"reason": reason,
	}

func evaluate_control_state(
	source: String,
	rc_fresh: bool,
	rc_bridge_online: bool,
	rc_valid: bool,
	window_focused: bool,
	modal_open: bool,
	env_open: bool,
	text_editing: bool,
	quick_menu_open: bool = false
) -> Dictionary:
	var rc_link_lost := (source == "RC2" and not rc_fresh)
	var rc_link_reason := "OK"
	if not rc_bridge_online:
		rc_link_reason = "BRIDGE_OFFLINE"
	elif not rc_valid:
		rc_link_reason = "RC2_DISCONNECTED"
	elif not rc_fresh:
		rc_link_reason = "RC2_STALE"

	var keyboard_focus_lost := (source == "TECLADO" and not window_focused)
	var failsafe_disarm := rc_link_lost or keyboard_focus_lost
	var failsafe_reason := "NONE"
	if rc_link_lost:
		failsafe_reason = rc_link_reason
	elif keyboard_focus_lost:
		failsafe_reason = "KEYBOARD_FOCUS_LOST"

	var ui_blocking := modal_open or env_open or quick_menu_open
	var allow_rc2_control := (source == "RC2" and rc_fresh and not modal_open and not quick_menu_open)
	var allow_keyboard_flight := (source == "TECLADO" and window_focused and not ui_blocking and not text_editing)
	var allow_keyboard_shortcuts := (window_focused and not text_editing)
	var allow_keyboard_camera := (window_focused and not ui_blocking and not text_editing)
	var parallel_active := (source == "RC2" and rc_fresh and not window_focused)

	return {
		"rc_link_lost": rc_link_lost,
		"rc_link_reason": rc_link_reason,
		"keyboard_focus_lost": keyboard_focus_lost,
		"failsafe_disarm": failsafe_disarm,
		"failsafe_reason": failsafe_reason,
		"allow_rc2_control": allow_rc2_control,
		"allow_keyboard_flight": allow_keyboard_flight,
		"allow_keyboard_shortcuts": allow_keyboard_shortcuts,
		"allow_keyboard_camera": allow_keyboard_camera,
		"parallel_active": parallel_active,
	}

func get_snapshot() -> Dictionary:
	var screens := list_screens()
	return {
		"op_mode": op_mode,
		"op_mode_label": str(OP_MODE_LABELS.get(op_mode, "Paralela")),
		"screen_index": screen_index,
		"screen_number": screen_index + 1,
		"screen_count": screens.size(),
		"screens": screens,
		"window_mode": window_mode,
		"window_mode_label": str(WINDOW_MODE_LABELS.get(window_mode, "Janela")),
		"max_fps": max_fps,
		"quality": quality,
		"quality_label": str(QUALITY_LABELS.get(quality, "Média")),
		"audio_out": audio_out,
		"music_enabled": music_enabled,
		"display_server": get_display_server_label(),
		"is_wayland": is_wayland(),
	}
