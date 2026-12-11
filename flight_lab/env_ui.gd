extends Control
## Non-intrusive "Ambiente de operação" configuration overlay (FLIGHT-EXP01-A, RF-09).

const OperationEnv = preload("res://operation_env.gd")

signal op_mode_selected(mode_id: String)
signal screen_selected(screen_idx: int)
signal window_mode_selected(win_mode: String)
signal max_fps_selected(fps_limit: int)
signal quality_selected(quality_id: String)
signal source_selected(src_id: String)
signal audio_out_selected(audio_id: String)
signal music_enabled_selected(enabled: bool)
signal refresh_screens_requested()
signal closed()

const INK := Color("e9f1f6")
const MUTED := Color("9ab0c0")
const CYAN := Color("59d9ef")
const GREEN := Color("70e0aa")
const AMBER := Color("ffc777")
const RED := Color("ff8181")

var _panel := PanelContainer.new()
var _title_lbl := Label.new()
var _sub_lbl := Label.new()
var _close_btn := Button.new()

var _pill_rc2 := Label.new()
var _pill_focus := Label.new()
var _pill_parallel := Label.new()
var _pill_perf := Label.new()

var _op_mode_btns: Dictionary = {}
var _screens_row := HBoxContainer.new()
var _screen_btns: Dictionary = {}
var _refresh_btn := Button.new()
var _wayland_note := Label.new()
var _win_mode_btns: Dictionary = {}
var _fps_btns: Dictionary = {}
var _quality_btns: Dictionary = {}
var _source_btns: Dictionary = {}
var _source_note := Label.new()
var _audio_btns: Dictionary = {}
var _music_btns: Dictionary = {}

var _screens_sig := ""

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
	_layout()

func close() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	closed.emit()

func toggle() -> void:
	if visible:
		close()
	else:
		open()

func is_open() -> bool:
	return visible

func _make_panel_style(bg: Color, border: Color, border_w: int = 1, radius: int = 12) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(border_w)
	st.set_corner_radius_all(radius)
	st.set_content_margin_all(14)
	return st

func _style_btn(b: Button, bg: Color, border: Color, fg: Color = INK) -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = Color(bg.r, bg.g, bg.b, 0.92)
	n.border_color = border
	n.set_border_width_all(1)
	n.set_corner_radius_all(8)
	n.set_content_margin_all(6)
	var h := n.duplicate()
	h.border_color = CYAN
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", Color("ffffff"))

func _make_btn(caption: String, min_w: float = 84.0, min_h: float = 28.0) -> Button:
	var b := Button.new()
	b.text = caption
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.add_theme_font_size_override("font_size", 11)
	_style_btn(b, Color("10202b"), Color("2f4b5e"))
	return b

func _make_row(label_txt: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = label_txt
	lbl.custom_minimum_size = Vector2(150.0, 26.0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", MUTED)
	row.add_child(lbl)
	return row

func _build_ui() -> void:
	_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.035, 0.072, 0.105, 0.96), CYAN, 2, 14))
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	_panel.add_child(root)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	root.add_child(header)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)

	_title_lbl.text = "AMBIENTE DE OPERAÇÃO"
	_title_lbl.add_theme_font_size_override("font_size", 16)
	_title_lbl.add_theme_color_override("font_color", INK)
	title_box.add_child(_title_lbl)

	_sub_lbl.text = "Independência DJI RC 2, foco de janela, monitores e desempenho"
	_sub_lbl.add_theme_font_size_override("font_size", 11)
	_sub_lbl.add_theme_color_override("font_color", MUTED)
	title_box.add_child(_sub_lbl)

	_close_btn = _make_btn("FECHAR (F8 / ESC)", 128.0, 30.0)
	_close_btn.pressed.connect(close)
	_style_btn(_close_btn, Color("1a2d3d"), Color("3d5f75"))
	header.add_child(_close_btn)

	# Status banner
	var status_panel := PanelContainer.new()
	status_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("0a1721"), Color("264052"), 1, 8))
	root.add_child(status_panel)

	var status_grid := GridContainer.new()
	status_grid.columns = 2
	status_grid.add_theme_constant_override("h_separation", 16)
	status_grid.add_theme_constant_override("v_separation", 4)
	status_panel.add_child(status_grid)

	for p_lbl in [_pill_rc2, _pill_focus, _pill_parallel, _pill_perf]:
		p_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p_lbl.add_theme_font_size_override("font_size", 11)
		p_lbl.add_theme_color_override("font_color", INK)
		status_grid.add_child(p_lbl)

	# Modalidade operacional
	var r_op := _make_row("Modalidade:")
	root.add_child(r_op)
	for mid in OperationEnv.OP_MODES:
		var cap := str(OperationEnv.OP_MODE_LABELS.get(mid, mid))
		var b := _make_btn(cap, 126.0, 28.0)
		b.pressed.connect(func() -> void: op_mode_selected.emit(mid))
		r_op.add_child(b)
		_op_mode_btns[mid] = b

	# Monitor selection
	var r_scr := _make_row("Monitor:")
	root.add_child(r_scr)
	_screens_row.add_theme_constant_override("separation", 6)
	_screens_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r_scr.add_child(_screens_row)
	_refresh_btn = _make_btn("↻ Atualizar", 84.0, 28.0)
	_refresh_btn.pressed.connect(func() -> void: refresh_screens_requested.emit())
	r_scr.add_child(_refresh_btn)

	_wayland_note.text = "Wayland: Tela cheia escolhe o monitor; em Janela use Super+Shift+←/→."
	_wayland_note.add_theme_font_size_override("font_size", 10)
	_wayland_note.add_theme_color_override("font_color", AMBER)
	root.add_child(_wayland_note)

	# Apresentação da janela
	var r_win := _make_row("Apresentação:")
	root.add_child(r_win)
	for wid in OperationEnv.WINDOW_MODES:
		var cap := str(OperationEnv.WINDOW_MODE_LABELS.get(wid, wid))
		var b := _make_btn(cap, 108.0, 28.0)
		b.pressed.connect(func() -> void: window_mode_selected.emit(wid))
		r_win.add_child(b)
		_win_mode_btns[wid] = b

	# Limite de FPS
	var r_fps := _make_row("Limite de FPS:")
	root.add_child(r_fps)
	for fps_val in OperationEnv.FPS_PRESETS:
		var cap := "Ilimitado" if fps_val == 0 else "%d FPS" % fps_val
		var b := _make_btn(cap, 72.0, 28.0)
		b.pressed.connect(func() -> void: max_fps_selected.emit(fps_val))
		r_fps.add_child(b)
		_fps_btns[fps_val] = b

	# Qualidade gráfica
	var r_qual := _make_row("Qualidade gráfica:")
	root.add_child(r_qual)
	for qid in OperationEnv.QUALITY_PRESETS:
		var cap := str(OperationEnv.QUALITY_LABELS.get(qid, qid))
		var b := _make_btn(cap, 92.0, 28.0)
		b.pressed.connect(func() -> void: quality_selected.emit(qid))
		r_qual.add_child(b)
		_quality_btns[qid] = b

	# Dispositivo de pilotagem
	var r_src := _make_row("Dispositivo:")
	root.add_child(r_src)
	for src_pair in [["RC2", "DJI RC 2"], ["TECLADO", "Teclado"]]:
		var sid: String = src_pair[0]
		var b := _make_btn(src_pair[1], 106.0, 28.0)
		b.pressed.connect(func() -> void: source_selected.emit(sid))
		r_src.add_child(b)
		_source_btns[sid] = b
	_source_note.text = "Troca permitida apenas em solo"
	_source_note.add_theme_font_size_override("font_size", 10)
	_source_note.add_theme_color_override("font_color", MUTED)
	_source_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r_src.add_child(_source_note)

	# Saída de áudio
	var r_aud := _make_row("Saída de áudio:")
	root.add_child(r_aud)
	for aud_pair in [["hdmi", "HDMI"], ["default", "Padrão do sistema"]]:
		var aid: String = aud_pair[0]
		var b := _make_btn(aud_pair[1], 124.0, 28.0)
		b.pressed.connect(func() -> void: audio_out_selected.emit(aid))
		r_aud.add_child(b)
		_audio_btns[aid] = b

	# Música de fundo (Modo Game)
	var r_mus := _make_row("Música (Modo Game):")
	root.add_child(r_mus)
	for mus_pair in [[true, "Ligada"], [false, "Desligada"]]:
		var m_on: bool = mus_pair[0]
		var b := _make_btn(mus_pair[1], 112.0, 28.0)
		b.pressed.connect(func() -> void: music_enabled_selected.emit(m_on))
		r_mus.add_child(b)
		_music_btns[m_on] = b

func _layout() -> void:
	var w := size.x
	var h := size.y
	if w < 100.0 or h < 100.0:
		return
	var pw := clampf(w - 40.0, 520.0, 690.0)
	var ph := clampf(h - 40.0, 445.0, 525.0)
	_panel.position = Vector2((w - pw) * 0.5, (h - ph) * 0.5)
	_panel.size = Vector2(pw, ph)

func _rebuild_screen_buttons(screens: Array) -> void:
	var sig := ""
	for s in screens:
		if s is Dictionary:
			sig += str(s.get("label", "")) + ";"
	if sig == _screens_sig and not _screen_btns.is_empty():
		return
	_screens_sig = sig
	for ch in _screens_row.get_children():
		_screens_row.remove_child(ch)
		ch.queue_free()
	_screen_btns.clear()
	for s in screens:
		if not (s is Dictionary):
			continue
		var idx := int(s.get("index", 0))
		var lbl := str(s.get("label", "Monitor %d" % (idx + 1)))
		var b := _make_btn(lbl, 132.0, 28.0)
		b.pressed.connect(func() -> void: screen_selected.emit(idx))
		_screens_row.add_child(b)
		_screen_btns[idx] = b

func _apply_selected_style(btns: Dictionary, active_key: Variant, accent: Color = CYAN) -> void:
	for k in btns.keys():
		var b: Button = btns[k]
		if k == active_key:
			_style_btn(b, Color("14364a"), accent, Color("ffffff"))
		else:
			_style_btn(b, Color("10202b"), Color("2f4b5e"), MUTED)

func update_state(snap: Dictionary) -> void:
	if not visible:
		return
	var env_snap: Dictionary = snap.get("op_env", {})
	var screens: Array = env_snap.get("screens", [])
	_rebuild_screen_buttons(screens)

	var src := str(snap.get("source", "RC2"))
	var fresh := bool(snap.get("fresh", false))
	var valid := bool(snap.get("valid", false))
	var bridge_on := bool(snap.get("rc_bridge_online", false))
	var focused := bool(snap.get("window_focused", true))
	var parallel := bool(snap.get("parallel_active", false))

	if fresh:
		_pill_rc2.text = "RC 2: LIVE (%s)" % str(snap.get("age", "0 ms"))
		_pill_rc2.add_theme_color_override("font_color", GREEN)
	elif bridge_on and valid:
		_pill_rc2.text = "RC 2: DESATUALIZADO (STALE)"
		_pill_rc2.add_theme_color_override("font_color", AMBER)
	elif bridge_on:
		_pill_rc2.text = "RC 2: DESCONECTADO"
		_pill_rc2.add_theme_color_override("font_color", RED)
	else:
		_pill_rc2.text = "RC 2: BRIDGE OFFLINE"
		_pill_rc2.add_theme_color_override("font_color", RED)

	_pill_focus.text = "Foco da janela: FOCADA" if focused else "Foco da janela: SEM FOCO (teclado isolado)"
	_pill_focus.add_theme_color_override("font_color", GREEN if focused else CYAN)

	if parallel:
		_pill_parallel.text = "Operação paralela: ATIVA EM 2º PLANO"
		_pill_parallel.add_theme_color_override("font_color", CYAN)
	elif src == "RC2" and fresh:
		_pill_parallel.text = "Operação paralela: PRONTA (RC 2 independente)"
		_pill_parallel.add_theme_color_override("font_color", GREEN)
	else:
		_pill_parallel.text = "Operação paralela: INATIVA (%s)" % src
		_pill_parallel.add_theme_color_override("font_color", AMBER)

	var fps_now := int(snap.get("fps", 0))
	var ft_ms := float(snap.get("frame_time_ms", 16.6))
	var ds_lbl := str(env_snap.get("display_server", ""))
	_pill_perf.text = "Desempenho: %d FPS (%.1f ms) · %s" % [fps_now, ft_ms, ds_lbl]
	_pill_perf.add_theme_color_override("font_color", INK)

	_apply_selected_style(_op_mode_btns, str(env_snap.get("op_mode", "PARALELA")), CYAN)
	_apply_selected_style(_screen_btns, int(env_snap.get("screen_index", 0)), GREEN)
	_apply_selected_style(_win_mode_btns, str(env_snap.get("window_mode", "WINDOWED")), CYAN)
	_apply_selected_style(_fps_btns, int(env_snap.get("max_fps", 60)), CYAN)
	_apply_selected_style(_quality_btns, str(env_snap.get("quality", "MEDIA")), CYAN)
	_apply_selected_style(_source_btns, src, GREEN)
	_apply_selected_style(_audio_btns, str(env_snap.get("audio_out", "hdmi")), CYAN)
	_apply_selected_style(_music_btns, bool(env_snap.get("music_enabled", true)), GREEN)

	_wayland_note.visible = bool(env_snap.get("is_wayland", false))
	var airborne := bool(snap.get("airborne", false))
	_source_note.text = "Pouso necessário para trocar" if airborne else "Troca imediata em solo"
	_source_note.add_theme_color_override("font_color", AMBER if airborne else MUTED)
