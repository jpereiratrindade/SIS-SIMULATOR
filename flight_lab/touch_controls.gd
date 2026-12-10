extends Control
## Clickable DJI Fly-style operational controls overlay (non-focus-stealing).

signal action_triggered(action_name: String)

var _buttons: Dictionary = {}
var _right_box := VBoxContainer.new()
var _bottom_box := HBoxContainer.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	resized.connect(_layout)
	_layout()

func _make_btn(key: String, caption: String, action_name: String, min_w: float = 104.0, min_h: float = 30.0) -> Button:
	var b := Button.new()
	b.text = caption
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.add_theme_font_size_override("font_size", 11)
	b.pressed.connect(func() -> void: action_triggered.emit(action_name))
	_style_btn(b, Color("142430"), Color("3b5769"), Color("e9f1f6"))
	_buttons[key] = b
	return b

func _style_btn(b: Button, bg: Color, border: Color, fg: Color) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(bg.r, bg.g, bg.b, 0.90)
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
	_right_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_box.add_theme_constant_override("separation", 6)
	add_child(_right_box)
	_right_box.add_child(_make_btn("photo", "FOTO (K)", "take_photo", 118.0, 34.0))
	_right_box.add_child(_make_btn("record", "FILMAR (V)", "toggle_record", 118.0, 34.0))
	_right_box.add_child(_make_btn("interval", "INT: ÚNICA", "toggle_photo_interval", 118.0, 28.0))
	_right_box.add_child(_make_btn("gimbal", "GIMBAL 0/-90", "gimbal_recenter_90", 118.0, 28.0))
	_right_box.add_child(_make_btn("sound", "SOM: ON", "toggle_sound", 118.0, 28.0))

	_bottom_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_box.add_theme_constant_override("separation", 6)
	add_child(_bottom_box)
	_bottom_box.add_child(_make_btn("home", "HOME RTH (H)", "toggle_rth", 104.0, 30.0))
	_bottom_box.add_child(_make_btn("set_home", "SET HOME (U)", "set_home", 98.0, 30.0))
	_bottom_box.add_child(_make_btn("pause", "PAUSE (P)", "flight_pause", 86.0, 30.0))
	_bottom_box.add_child(_make_btn("mode", "MODO: NORM", "cycle_mode", 96.0, 30.0))
	_bottom_box.add_child(_make_btn("scenario", "DESAFIO (N)", "next_scenario", 108.0, 30.0))
	_bottom_box.add_child(_make_btn("wind", "VENTO (B)", "cycle_wind", 92.0, 30.0))
	_bottom_box.add_child(_make_btn("gnss", "GNSS (T)", "toggle_gnss", 88.0, 30.0))
	_bottom_box.add_child(_make_btn("apas", "APAS (O)", "toggle_apas", 86.0, 30.0))
	_bottom_box.add_child(_make_btn("game", "GAME (F4)", "toggle_game_mode", 98.0, 30.0))

func _layout() -> void:
	var w := size.x
	var h := size.y
	if w < 800.0 or h < 450.0:
		visible = false
		return
	visible = true
	_right_box.position = Vector2(w - 134.0, h - 258.0)
	_bottom_box.position = Vector2(162.0, h - 144.0)

func update_state(snap: Dictionary) -> void:
	if not visible:
		return
	var modal_open := bool(snap.get("game_modal_open", false))
	_right_box.visible = not modal_open
	_bottom_box.visible = not modal_open
	if modal_open:
		return
	var rec: bool = bool(snap.get("recording", false))
	var rth: bool = bool(snap.get("rth_active", false))
	var pause: bool = bool(snap.get("flight_pause", false))
	var gnss: bool = bool(snap.get("gnss_enabled", true))
	var apas: bool = bool(snap.get("apas_enabled", true))
	var interval_s: int = int(snap.get("photo_interval_s", 0))
	var mode_str: String = str(snap.get("mode", "NORMAL"))
	var wind_lbl: String = str(snap.get("wind_label", "CALMO"))

	var b_photo: Button = _buttons["photo"]
	b_photo.text = "FOTO (%d)" % int(snap.get("photo_count", 0))

	var b_rec: Button = _buttons["record"]
	b_rec.text = "PARAR REC" if rec else "FILMAR (V)"
	_style_btn(b_rec, Color("5a171c") if rec else Color("142430"), Color("ff6565") if rec else Color("3b5769"), Color("ffffff"))

	var b_int: Button = _buttons["interval"]
	b_int.text = "INT: ÚNICA" if interval_s == 0 else "INT: %ds" % interval_s

	var b_home: Button = _buttons["home"]
	b_home.text = "PARAR RTH" if rth else "HOME RTH (H)"
	_style_btn(b_home, Color("4b3511") if rth else Color("142430"), Color("ffc777") if rth else Color("3b5769"), Color("ffffff"))

	var b_pause: Button = _buttons["pause"]
	_style_btn(b_pause, Color("4b3511") if pause else Color("142430"), Color("ffc777") if pause else Color("3b5769"), Color("ffffff"))

	_buttons["mode"].text = "MODO: " + mode_str.substr(0, 4)
	_buttons["scenario"].text = "DESAFIO: " + str(snap.get("scenario", "LIVRE")).substr(0, 4)
	_buttons["wind"].text = "VENTO: " + wind_lbl.substr(0, 4)

	var b_gnss: Button = _buttons["gnss"]
	b_gnss.text = "GNSS: ON" if gnss else "ATTI"
	_style_btn(b_gnss, Color("142430") if gnss else Color("4b3511"), Color("70e0aa") if gnss else Color("ffc777"), Color("ffffff"))

	var b_apas: Button = _buttons["apas"]
	b_apas.text = "APAS: ON" if apas else "APAS: OFF"
	_style_btn(b_apas, Color("142430") if apas else Color("3d1b20"), Color("70e0aa") if apas else Color("ff8181"), Color("ffffff"))

	var muted := bool(snap.get("sound_muted", false))
	var b_sound: Button = _buttons["sound"]
	b_sound.text = "SOM: OFF" if muted else "SOM: ON"
	_style_btn(b_sound, Color("3d1b20") if muted else Color("142430"), Color("ff8181") if muted else Color("70e0aa"), Color("ffffff"))

	var g_info: Dictionary = snap.get("game", {})
	var g_active := bool(g_info.get("active", false))
	var b_game: Button = _buttons["game"]
	b_game.text = "MENU GAME" if g_active else "GAME (F4)"
	_style_btn(b_game, Color("0f3a30") if g_active else Color("142430"), Color("70e0aa") if g_active else Color("fbbf24"), Color("ffffff"))
