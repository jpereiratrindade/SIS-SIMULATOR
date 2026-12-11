extends Control
## RC 2 operated 4x4 Quick Menu OSD (100% mouse-free, works without window focus).

signal action_triggered(action_name: String)
signal cursor_moved()
signal closed()

const INK := Color("e9f1f6")
const MUTED := Color("9ab0c0")
const CYAN := Color("59d9ef")
const GREEN := Color("70e0aa")
const AMBER := Color("ffc777")
const RED := Color("ff8181")

const COLS := 4
const ITEMS := [
	{"id": "toggle_rth", "title": "HOME / RTH", "auto_close": true},
	{"id": "set_home", "title": "SET HOME", "auto_close": true},
	{"id": "flight_pause", "title": "FLIGHT PAUSE", "auto_close": true},
	{"id": "take_photo", "title": "FOTO", "auto_close": true},
	{"id": "toggle_record", "title": "GRAVAR REC", "auto_close": true},
	{"id": "gimbal_recenter_90", "title": "GIMBAL 0/-90", "auto_close": false},
	{"id": "toggle_arm", "title": "ARMAR / DESARM.", "auto_close": true},
	{"id": "cycle_mode", "title": "MODO VOO", "auto_close": false},
	{"id": "cycle_camera", "title": "CÂMERA", "auto_close": false},
	{"id": "cycle_world", "title": "MUNDO", "auto_close": false},
	{"id": "toggle_game_mode", "title": "MODO GAME", "auto_close": true},
	{"id": "cycle_wind", "title": "VENTO", "auto_close": false},
	{"id": "toggle_gnss", "title": "GNSS / ATTI", "auto_close": false},
	{"id": "toggle_apas", "title": "APAS", "auto_close": false},
	{"id": "toggle_sound", "title": "SOM", "auto_close": false},
	{"id": "reset_drone", "title": "REINICIAR", "auto_close": true},
	{"id": "create_room", "title": "SALA ONLINE", "auto_close": true},
]

var selected_idx: int = 0
var _wait_dials_neutral: bool = false
var _nav_dir := Vector2i.ZERO
var _nav_hold_t: float = 0.0
var _nav_repeated: bool = false
var _dial_l_dir: int = 0
var _dial_r_prev: int = 0

var _panel := PanelContainer.new()
var _tile_btns: Array[Button] = []
var _tile_subs: Array[Label] = []
var _status_lbl := Label.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	visible = false
	resized.connect(_layout)
	_layout()

func open() -> void:
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_wait_dials_neutral = true
	_nav_dir = Vector2i.ZERO
	_nav_hold_t = 0.0
	_nav_repeated = false
	_dial_l_dir = 0
	_dial_r_prev = 0
	_refresh_highlight()
	_layout()

func close() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wait_dials_neutral = false
	closed.emit()

func is_open() -> bool:
	return visible

func move_cursor(dx: int, dy: int) -> void:
	if ITEMS.is_empty():
		return
	var col := selected_idx % COLS
	var row := int(selected_idx / COLS)
	var rows := int(ceil(float(ITEMS.size()) / float(COLS)))
	col = posmod(col + dx, COLS)
	row = posmod(row + dy, rows)
	selected_idx = clampi(row * COLS + col, 0, ITEMS.size() - 1)
	_refresh_highlight()
	cursor_moved.emit()

func confirm_selected() -> void:
	if selected_idx < 0 or selected_idx >= ITEMS.size():
		return
	var item: Dictionary = ITEMS[selected_idx]
	var act: String = str(item["id"])
	action_triggered.emit(act)
	if bool(item.get("auto_close", false)):
		close()

func _make_panel_style(bg: Color, border: Color, bw: int = 1, rad: int = 12) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(bw)
	st.set_corner_radius_all(rad)
	st.set_content_margin_all(12)
	return st

func _style_tile(b: Button, selected: bool, active_accent: bool = false) -> void:
	var bg := Color("163a50") if selected else Color("0d1c27")
	var border := CYAN if selected else (GREEN if active_accent else Color("294354"))
	var st := _make_panel_style(bg, border, 2 if selected else 1, 9)
	st.set_content_margin_all(8)
	var hv := st.duplicate()
	hv.border_color = CYAN
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)

func _build_ui() -> void:
	_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.032, 0.070, 0.104, 0.96), CYAN, 2, 14))
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	_panel.add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	root.add_child(header)

	var tbox := VBoxContainer.new()
	tbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tbox.add_theme_constant_override("separation", 2)
	header.add_child(tbox)

	var title := Label.new()
	title.text = "MENU RÁPIDO RC 2  (SEM MOUSE)"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", INK)
	tbox.add_child(title)

	_status_lbl.text = "Em voo: pairado automático ativo (Flight Pause)"
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.add_theme_color_override("font_color", GREEN)
	_status_lbl.clip_text = true
	tbox.add_child(_status_lbl)

	var close_btn := Button.new()
	close_btn.text = "FECHAR (Dial R- / ESC)"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(150.0, 28.0)
	close_btn.add_theme_font_size_override("font_size", 11)
	close_btn.pressed.connect(close)
	_style_tile(close_btn, false, false)
	close_btn.add_theme_color_override("font_color", INK)
	header.add_child(close_btn)

	var grid := GridContainer.new()
	grid.columns = COLS
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(grid)

	for i in range(ITEMS.size()):
		var item: Dictionary = ITEMS[i]
		var idx := i
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(148.0, 44.0)
		b.pressed.connect(func() -> void:
			selected_idx = idx
			confirm_selected()
		)
		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 3)
		b.add_child(vb)

		var l_title := Label.new()
		l_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l_title.text = str(item["title"])
		l_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l_title.add_theme_font_size_override("font_size", 12)
		l_title.add_theme_color_override("font_color", INK)
		vb.add_child(l_title)

		var l_sub := Label.new()
		l_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l_sub.text = "—"
		l_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l_sub.add_theme_font_size_override("font_size", 10)
		l_sub.add_theme_color_override("font_color", CYAN)
		vb.add_child(l_sub)

		grid.add_child(b)
		_tile_btns.append(b)
		_tile_subs.append(l_sub)

	var footer := Label.new()
	footer.text = "Stick Dir ou Dial L: navegar  •  Foto / Dial R →: confirmar  •  Dial R ←: fechar  •  2 Dials (0,45s): abrir/fechar"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.clip_text = true
	footer.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	footer.add_theme_font_size_override("font_size", 11)
	footer.add_theme_color_override("font_color", AMBER)
	root.add_child(footer)

	_refresh_highlight()

func _layout() -> void:
	var w := size.x
	var h := size.y
	if w < 100.0 or h < 100.0:
		return
	var max_w := maxf(200.0, w - 24.0)
	var max_h := maxf(200.0, h - 24.0)
	var pw := minf(720.0, max_w)
	var ph := minf(445.0, max_h)
	_panel.position = Vector2(maxf(12.0, (w - pw) * 0.5), maxf(12.0, (h - ph) * 0.5))
	_panel.size = Vector2(pw, ph)

func _refresh_highlight() -> void:
	for i in range(_tile_btns.size()):
		_style_tile(_tile_btns[i], i == selected_idx, false)

func handle_rc2_input(dt: float, axes: Vector4, dials: Vector2, rc_fresh: bool) -> void:
	if not visible or not rc_fresh:
		return
	if _wait_dials_neutral:
		if absf(dials.x) < 0.35 and absf(dials.y) < 0.35:
			_wait_dials_neutral = false
		else:
			return

	var dx := 0
	var dy := 0
	if axes.x >= 0.55:
		dx = 1
	elif axes.x <= -0.55:
		dx = -1
	if axes.y >= 0.55:
		dy = -1
	elif axes.y <= -0.55:
		dy = 1

	var cur_dir := Vector2i(dx, dy)
	if cur_dir == Vector2i.ZERO:
		_nav_dir = Vector2i.ZERO
		_nav_hold_t = 0.0
		_nav_repeated = false
	elif cur_dir != _nav_dir:
		_nav_dir = cur_dir
		_nav_hold_t = 0.0
		_nav_repeated = false
		move_cursor(cur_dir.x, cur_dir.y)
	else:
		_nav_hold_t += dt
		var wait_s := 0.16 if _nav_repeated else 0.28
		if _nav_hold_t >= wait_s:
			_nav_hold_t = 0.0
			_nav_repeated = true
			move_cursor(cur_dir.x, cur_dir.y)

	# Dial L steps prev/next tile when pushed past extreme
	var dl := 1 if dials.x >= 0.70 else (-1 if dials.x <= -0.70 else 0)
	if dl != 0 and dl != _dial_l_dir:
		selected_idx = posmod(selected_idx + dl, ITEMS.size())
		_refresh_highlight()
		cursor_moved.emit()
	_dial_l_dir = dl

	# Dial R confirms (+) or closes (-)
	var dr := 1 if dials.y >= 0.70 else (-1 if dials.y <= -0.70 else 0)
	if dr != 0 and dr != _dial_r_prev:
		_dial_r_prev = dr
		if dr > 0:
			confirm_selected()
		else:
			close()
		return
	_dial_r_prev = dr

func update_state(snap: Dictionary) -> void:
	if not visible:
		return
	var airborne := bool(snap.get("airborne", false))
	var rth_on := bool(snap.get("rth_active", false))
	var pause_on := bool(snap.get("flight_pause", false))
	if airborne:
		_status_lbl.text = "Em voo: %s • %s" % [
			"RTH ATIVO" if rth_on else ("PAIRADO SEGURO" if pause_on else "CONTROLE ATIVO"),
			str(snap.get("world_id", "LEGACY")),
		]
	else:
		_status_lbl.text = "Em solo • %s • %s" % [
			str(snap.get("world_id", "LEGACY")),
			"ARMADO" if bool(snap.get("armed", false)) else "PRONTO",
		]

	var rec_on := bool(snap.get("recording", false))
	var g_info: Dictionary = snap.get("game", {})
	var m_info: Dictionary = snap.get("mission", {})
	var game_on := bool(g_info.get("active", false)) or bool(m_info.get("active", false))
	var gimb := float(snap.get("gimbal_deg", -7.0))
	var armed_on := bool(snap.get("armed", false))
	var gnss_on := bool(snap.get("gnss_enabled", true))
	var apas_on := bool(snap.get("apas_enabled", true))
	var muted := bool(snap.get("sound_muted", false))

	var mp_info: Dictionary = snap.get("mp", {})
	var mp_sub := ("SALA " + str(mp_info.get("room_code", ""))) if bool(mp_info.get("in_room", false)) else "CRIAR SALA"
	var subs := [
		"PARAR RTH" if rth_on else "RETORNAR",
		"%.0fm, %.0fm" % [float(snap.get("drone_pos_xz", Vector2.ZERO).x), float(snap.get("drone_pos_xz", Vector2.ZERO).y)],
		"LIBERAR" if pause_on else "FREIAR",
		"%d FOTOS" % int(snap.get("photo_count", 0)),
		"GRAVANDO" if rec_on else "INICIAR",
		"%+.0f°" % gimb,
		"DESARMAR" if armed_on else "ARMAR",
		str(snap.get("mode", "NORMAL")),
		str(snap.get("camera", "EXTERNA")),
		str(snap.get("world_id", "LEGACY")),
		"ABRIR LOBBY" if game_on else "ENTRAR",
		str(snap.get("wind_profile", "BRISA")),
		"GNSS ON" if gnss_on else "ATTI",
		"APAS ON" if apas_on else "APAS OFF",
		"MUDO" if muted else "LIGADO",
		"HOME PAD",
		mp_sub,
	]
	for i in range(mini(subs.size(), _tile_subs.size())):
		_tile_subs[i].text = str(subs[i])
