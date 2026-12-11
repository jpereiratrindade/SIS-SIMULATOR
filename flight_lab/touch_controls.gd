extends Control
## Minimal DJI Fly-style side action pills (non-focus-stealing, zero bottom clutter).

signal action_triggered(action_name: String)

var _buttons: Dictionary = {}
var _left_box := VBoxContainer.new()
var _right_box := VBoxContainer.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	resized.connect(_layout)
	_layout()

func _make_btn(key: String, caption: String, action_name: String, min_w: float = 96.0, min_h: float = 28.0) -> Button:
	var b := Button.new()
	b.text = caption
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.add_theme_font_size_override("font_size", 10)
	b.pressed.connect(func() -> void: action_triggered.emit(action_name))
	_style_btn(b, Color("10202b"), Color("2f4b5e"), Color("e9f1f6"))
	_buttons[key] = b
	return b

func _style_btn(b: Button, bg: Color, border: Color, fg: Color) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(bg.r, bg.g, bg.b, 0.84)
	normal.border_color = border
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(8)
	var hover := normal.duplicate()
	hover.border_color = Color("59d9ef")
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", Color("ffffff"))

func _build_ui() -> void:
	_left_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_box.add_theme_constant_override("separation", 6)
	add_child(_left_box)
	_left_box.add_child(_make_btn("home", "HOME (H)", "toggle_rth", 92.0, 26.0))
	_left_box.add_child(_make_btn("pause", "PAUSE (P)", "flight_pause", 92.0, 26.0))
	_left_box.add_child(_make_btn("mode", "MODO: NORM", "cycle_mode", 92.0, 26.0))
	_left_box.add_child(_make_btn("world", "MUNDO: LEG", "cycle_world", 92.0, 26.0))
	_left_box.add_child(_make_btn("env", "AMBIENTE (F8)", "toggle_env_ui", 92.0, 26.0))

	_right_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_box.add_theme_constant_override("separation", 6)
	add_child(_right_box)
	_right_box.add_child(_make_btn("photo", "FOTO (K)", "take_photo", 102.0, 30.0))
	_right_box.add_child(_make_btn("record", "REC (V)", "toggle_record", 102.0, 30.0))
	_right_box.add_child(_make_btn("gimbal", "GIMB 0/-90", "gimbal_recenter_90", 102.0, 26.0))
	_right_box.add_child(_make_btn("sound", "SOM: ON", "toggle_sound", 102.0, 26.0))
	_right_box.add_child(_make_btn("audio_out", "SAÍDA: HDMI", "cycle_audio_out", 102.0, 26.0))
	_right_box.add_child(_make_btn("game", "GAME (F4)", "toggle_game_mode", 102.0, 28.0))

func _layout() -> void:
	var w := size.x
	var h := size.y
	if w < 800.0 or h < 450.0:
		visible = false
		return
	visible = true
	_left_box.position = Vector2(16.0, clampf(h * 0.34, 86.0, h - 355.0))
	_right_box.position = Vector2(w - 118.0, clampf(h * 0.34, 96.0, h - 250.0))

func update_state(snap: Dictionary) -> void:
	if not visible:
		return
	var modal_open := bool(snap.get("game_modal_open", false)) or bool(snap.get("env_open", false)) or bool(snap.get("rc2_menu_open", false))
	_left_box.visible = not modal_open
	_right_box.visible = not modal_open
	if modal_open:
		return

	var h := size.y
	var diag_open := bool(snap.get("hud_details", false))
	if diag_open:
		_right_box.position.y = maxf(400.0, h - 248.0)
	else:
		_right_box.position.y = clampf(h * 0.34, 96.0, h - 250.0)

	var rec: bool = bool(snap.get("recording", false))
	var rth: bool = bool(snap.get("rth_active", false))
	var pause: bool = bool(snap.get("flight_pause", false))
	var mode_str: String = str(snap.get("mode", "NORMAL"))

	var b_photo: Button = _buttons["photo"]
	b_photo.text = "FOTO (%d)" % int(snap.get("photo_count", 0))

	var b_rec: Button = _buttons["record"]
	b_rec.text = "PARAR REC" if rec else "REC (V)"
	_style_btn(b_rec, Color("5a171c") if rec else Color("10202b"), Color("ff6565") if rec else Color("2f4b5e"), Color("ffffff"))

	var b_home: Button = _buttons["home"]
	b_home.text = "PARAR RTH" if rth else "HOME (H)"
	_style_btn(b_home, Color("4b3511") if rth else Color("10202b"), Color("ffc777") if rth else Color("2f4b5e"), Color("ffffff"))

	var b_pause: Button = _buttons["pause"]
	_style_btn(b_pause, Color("4b3511") if pause else Color("10202b"), Color("ffc777") if pause else Color("2f4b5e"), Color("ffffff"))

	_buttons["mode"].text = "MODO: " + mode_str.substr(0, 4)
	_buttons["world"].text = "MUNDO: " + str(snap.get("world_id", "LEGACY"))
	var b_env: Button = _buttons["env"]
	var par_on := bool(snap.get("parallel_active", false))
	_style_btn(b_env, Color("10202b"), Color("59d9ef") if par_on else Color("2f4b5e"), Color("ffffff"))

	var muted := bool(snap.get("sound_muted", false))
	var b_sound: Button = _buttons["sound"]
	b_sound.text = "SOM: OFF" if muted else "SOM: ON"
	_style_btn(b_sound, Color("3d1b20") if muted else Color("10202b"), Color("ff8181") if muted else Color("70e0aa"), Color("ffffff"))

	var out_lbl := str(snap.get("audio_output", "PADRÃO"))
	var b_out: Button = _buttons["audio_out"]
	b_out.text = "SAÍDA: " + out_lbl
	_style_btn(b_out, Color("10202b"), Color("59d9ef") if out_lbl == "HDMI" else Color("2f4b5e"), Color("ffffff"))

	var g_info: Dictionary = snap.get("game", {})
	var m_info: Dictionary = snap.get("mission", {})
	var g_active := bool(g_info.get("active", false)) or bool(m_info.get("active", false))
	var b_game: Button = _buttons["game"]
	b_game.visible = not g_active
	if b_game.visible:
		_style_btn(b_game, Color("10202b"), Color("fbbf24"), Color("ffffff"))
