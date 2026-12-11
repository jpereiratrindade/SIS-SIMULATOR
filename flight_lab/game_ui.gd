extends Control
## Classic arcade Game Mode overlay: Avatar Lobby, Results Screen, and Persistent Hall of Fame.

const GameAvatars = preload("res://game_avatars.gd")

signal play_requested(limit_s: float)
signal resume_requested()
signal avatar_selected(avatar_id: String)
signal player_name_changed(new_name: String)
signal time_limit_selected(limit_s: float)
signal wind_profile_selected(profile: String)
signal gust_mode_selected(g_mode: int)
signal world_selected(world_id: String)
signal train_in_world_requested(world_id: String)
signal hall_reset_requested()
signal menu_toggled()
signal hall_toggled()
signal exit_game_requested()
signal music_toggled()
signal sound_toggled()
signal nav_moved()
signal nav_back()
signal mp_create_room_requested(server_url: String)
signal mp_join_room_requested(server_url: String, room_code: String)
signal mp_leave_room_requested()

class AvatarPortrait extends Control:
	var avatar_id: String = "falcon"
	var highlighted: bool = false

	func set_avatar(new_id: String, is_highlighted: bool = false) -> void:
		if avatar_id != new_id or highlighted != is_highlighted:
			avatar_id = new_id
			highlighted = is_highlighted
			queue_redraw()

	func _draw() -> void:
		var r := minf(size.x, size.y) * 0.44
		if r < 4.0:
			return
		GameAvatars.draw_avatar(self, size * 0.5, r, avatar_id, highlighted)

const INK := Color("e9f1f6")
const MUTED := Color("94adc0")
const CYAN := Color("59d9ef")
const GREEN := Color("70e0aa")
const AMBER := Color("ffc777")
const GOLD := Color("fbbf24")
const SILVER := Color("cbd5e1")
const BRONZE := Color("f59e0b")
const RED := Color("ff8181")
const BG_PANEL := Color(0.035, 0.075, 0.115, 0.96)
const BG_CARD := Color(0.065, 0.125, 0.180, 0.94)

var showing_hall: bool = false

var _last_snap: Dictionary = {}
var _last_render_key: String = ""
var _selected_limit_s: float = 120.0
var _confirm_reset: bool = false
var _confirm_reset_timer: float = 0.0

var _backdrop := ColorRect.new()
var _lobby_panel := PanelContainer.new()
var _hall_panel := PanelContainer.new()
var _results_panel := PanelContainer.new()
var _hud_strip := HBoxContainer.new()

# Lobby refs
var _lobby_record_lbl := Label.new()
var _spot_portrait := AvatarPortrait.new()
var _spot_name_lbl := Label.new()
var _spot_title_lbl := Label.new()
var _name_input := LineEdit.new()
var _avatar_cards: Dictionary = {} # id -> {btn, portrait, accent}
var _time_btns: Dictionary = {} # int(sec) -> Button
var _wind_btns: Dictionary = {} # profile -> Button
var _gust_btns: Dictionary = {} # int(mode) -> Button
var _world_btns: Dictionary = {} # world_id -> Button
var _world_hint_lbl := Label.new()
var _selected_world_id: String = "LEGACY"
var _btn_play := Button.new()
var _btn_continue := Button.new()
var _btn_train := Button.new()
var _btn_exit := Button.new()
var _lobby_hall_list := VBoxContainer.new()
var _lobby_stats_lbl := Label.new()
var _lobby_tip_lbl := Label.new()
var _lobby_row_lbls: Dictionary = {}
var _btn_lobby_music := Button.new()
var _btn_lobby_sound := Button.new()
var _mp_server_input := LineEdit.new()
var _mp_code_input := LineEdit.new()
var _mp_code_badge := Label.new()
var _mp_status_lbl := Label.new()
var _btn_mp_create := Button.new()
var _btn_mp_copy := Button.new()
var _btn_mp_join := Button.new()
var _btn_mp_leave := Button.new()

# Hall refs
var _hall_rows_box := VBoxContainer.new()
var _btn_reset_hall := Button.new()
var _btn_hall_play := Button.new()
var _hall_rc_lbl := Label.new()

# Results refs
var _res_banner_lbl := Label.new()
var _res_badge_lbl := Label.new()
var _res_portrait := AvatarPortrait.new()
var _res_pilot_lbl := Label.new()
var _res_medal_box := PanelContainer.new()
var _res_medal_lbl := Label.new()
var _res_breakdown_box := VBoxContainer.new()
var _res_hall_list := VBoxContainer.new()
var _btn_retry := Button.new()
var _btn_res_room := Button.new()
var _btn_res_swap := Button.new()
var _btn_res_hall := Button.new()
var _btn_res_exit := Button.new()
var _res_rc_lbl := Label.new()

# RC 2 hands-free navigation state
const RC_WORLD_ORDER := ["LEGACY", "ARENA", "PAMPA", "FARM"]
const RC_TIME_ORDER := [120, 90, 150]
const RC_WIND_ORDER := ["CALMO", "BRISA", "MODERADO", "FORTE", "ALEATORIO"]
var _rc_lobby_row: int = 0 # 0: Mundo, 1: Avatar, 2: Tempo, 3: Vento, 4: Rajadas, 5: Ação
var _rc_lobby_action: int = 0 # 0: Jogar, 1: Sala, 2: Treinar, 3: Hall, 4: Sair
var _rc_res_action: int = 0 # 0: Jogar novamente, 1: Sala, 2: Lobby, 3: Hall, 4: Sair
var _rc_wait_neutral: bool = false
var _rc_was_modal: bool = false
var _rc_nav_dir := Vector2i.ZERO
var _rc_nav_hold_t: float = 0.0
var _rc_nav_repeated: bool = false
var _rc_dial_l_prev: int = 0
var _rc_dial_r_prev: int = 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	resized.connect(_layout)
	_layout()
	_hide_all_views()

func _process(dt: float) -> void:
	if _confirm_reset:
		_confirm_reset_timer -= dt
		if _confirm_reset_timer <= 0.0:
			_confirm_reset = false
			_refresh_reset_button()

func _make_box_style(bg: Color, border: Color, width: int = 1, radius: int = 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 12
	s.content_margin_bottom = 12
	return s

func _style_btn(b: Button, bg: Color, border: Color, fg: Color = INK, font_px: int = 12, border_w: int = 1) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg
	normal.border_color = border
	normal.set_border_width_all(border_w)
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6
	var hover := normal.duplicate()
	hover.bg_color = bg.lightened(0.10)
	hover.border_color = border.lightened(0.25)
	var pressed := normal.duplicate()
	pressed.bg_color = bg.darkened(0.10)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_font_size_override("font_size", font_px)

func _make_btn(caption: String, min_size: Vector2, bg: Color = Color("132534"), border: Color = Color("3b5769"), fg: Color = INK, font_px: int = 12) -> Button:
	var b := Button.new()
	b.text = caption
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.custom_minimum_size = min_size
	_style_btn(b, bg, border, fg, font_px)
	return b

func _make_lbl(txt: String, px: int = 12, col: Color = INK, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, clip: bool = false) -> Label:
	var l := Label.new()
	l.text = txt
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	if clip:
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l

func _build_ui() -> void:
	_backdrop.color = Color(0.02, 0.05, 0.09, 0.68)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	_build_lobby_panel()
	_build_hall_panel()
	_build_results_panel()
	_build_hud_strip()

func _build_lobby_panel() -> void:
	_lobby_panel.add_theme_stylebox_override("panel", _make_box_style(BG_PANEL, CYAN, 2, 14))
	_lobby_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_lobby_panel.clip_contents = true
	add_child(_lobby_panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	_lobby_panel.add_child(root)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	root.add_child(hdr)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	hdr.add_child(title_col)
	title_col.add_child(_make_lbl("FLIGHT LAB // MODO GAME", 20, GOLD, HORIZONTAL_ALIGNMENT_LEFT, true))
	title_col.add_child(_make_lbl("CIRCUITO 3D ARCADE  •  ESCOLHA SEU AVATAR E ENTRE NO HALL DA FAMA", 10, MUTED, HORIZONTAL_ALIGNMENT_LEFT, true))

	_lobby_record_lbl = _make_lbl("RECORDE: —", 11, AMBER, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_lobby_record_lbl.custom_minimum_size = Vector2(120, 0)
	hdr.add_child(_lobby_record_lbl)

	_btn_lobby_music = _make_btn("♪ MÚSICA: ON", Vector2(102, 32), Color("102a24"), GREEN, GREEN, 11)
	_btn_lobby_music.pressed.connect(func() -> void:
		music_toggled.emit()
	)
	hdr.add_child(_btn_lobby_music)

	_btn_lobby_sound = _make_btn("🔊 SOM: ON", Vector2(90, 32), Color("102a24"), GREEN, GREEN, 11)
	_btn_lobby_sound.pressed.connect(func() -> void:
		sound_toggled.emit()
	)
	hdr.add_child(_btn_lobby_sound)

	var btn_open_hall := _make_btn("🏆 HALL COMPLETO", Vector2(124, 32), Color("1f2937"), GOLD, GOLD, 11)
	btn_open_hall.pressed.connect(func() -> void:
		open_hall()
	)
	hdr.add_child(btn_open_hall)

	# Body
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	root.add_child(body)

	# Left column: Avatar spotlight + picker + world + time + wind + PLAY
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(464, 0)
	left.add_theme_constant_override("separation", 5)
	body.add_child(left)

	var spot_card := PanelContainer.new()
	spot_card.add_theme_stylebox_override("panel", _make_box_style(BG_CARD, Color("2b485c"), 1, 10))
	left.add_child(spot_card)

	var spot_row := HBoxContainer.new()
	spot_row.add_theme_constant_override("separation", 12)
	spot_card.add_child(spot_row)

	_spot_portrait.custom_minimum_size = Vector2(68, 68)
	spot_row.add_child(_spot_portrait)

	var spot_info := VBoxContainer.new()
	spot_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spot_info.add_theme_constant_override("separation", 4)
	spot_row.add_child(spot_info)

	var spot_top := HBoxContainer.new()
	spot_top.add_theme_constant_override("separation", 8)
	spot_info.add_child(spot_top)
	_spot_name_lbl = _make_lbl("FALCON", 17, CYAN, HORIZONTAL_ALIGNMENT_LEFT, true)
	spot_top.add_child(_spot_name_lbl)
	_spot_title_lbl = _make_lbl("Águia Tática", 11, MUTED, HORIZONTAL_ALIGNMENT_LEFT, true)
	_spot_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spot_top.add_child(_spot_title_lbl)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	spot_info.add_child(name_row)
	name_row.add_child(_make_lbl("PILOTO:", 11, MUTED))

	_name_input.max_length = 18
	_name_input.placeholder_text = "CALLSIGN DO PILOTO"
	_name_input.custom_minimum_size = Vector2(180, 28)
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var le_style := _make_box_style(Color("0b1721"), Color("3b5769"), 1, 6)
	le_style.content_margin_top = 4
	le_style.content_margin_bottom = 4
	_name_input.add_theme_stylebox_override("normal", le_style)
	var le_focus := le_style.duplicate()
	le_focus.border_color = CYAN
	_name_input.add_theme_stylebox_override("focus", le_focus)
	_name_input.add_theme_color_override("font_color", INK)
	_name_input.add_theme_font_size_override("font_size", 13)
	_name_input.text_changed.connect(func(new_txt: String) -> void:
		player_name_changed.emit(new_txt)
	)
	_name_input.text_submitted.connect(func(new_txt: String) -> void:
		player_name_changed.emit(new_txt)
		_name_input.release_focus()
	)
	name_row.add_child(_name_input)

	var l_av_hdr := _make_lbl("ESCOLHA SEU AVATAR", 11, MUTED)
	left.add_child(l_av_hdr)
	_lobby_row_lbls[1] = l_av_hdr

	var av_grid := GridContainer.new()
	av_grid.columns = 3
	av_grid.add_theme_constant_override("h_separation", 6)
	av_grid.add_theme_constant_override("v_separation", 6)
	left.add_child(av_grid)

	for av in GameAvatars.get_all():
		var av_id := str(av["id"])
		var av_accent: Color = av["accent"]
		var card_btn := Button.new()
		card_btn.focus_mode = Control.FOCUS_NONE
		card_btn.mouse_filter = Control.MOUSE_FILTER_STOP
		card_btn.custom_minimum_size = Vector2(148, 46)
		_style_btn(card_btn, BG_CARD, Color("2e4a5d"), INK, 11, 1)
		card_btn.pressed.connect(func() -> void:
			avatar_selected.emit(av_id)
		)

		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.add_theme_constant_override("separation", 6)
		var pad := MarginContainer.new()
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pad.add_theme_constant_override("margin_left", 6)
		pad.add_theme_constant_override("margin_right", 6)
		pad.add_theme_constant_override("margin_top", 4)
		pad.add_theme_constant_override("margin_bottom", 4)
		pad.add_child(row)
		card_btn.add_child(pad)

		var p := AvatarPortrait.new()
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.custom_minimum_size = Vector2(38, 38)
		p.set_avatar(av_id, false)
		row.add_child(p)

		var txt_col := VBoxContainer.new()
		txt_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt_col.alignment = BoxContainer.ALIGNMENT_CENTER
		txt_col.add_theme_constant_override("separation", 1)
		row.add_child(txt_col)
		var l_name := _make_lbl(str(av["name"]), 11, av_accent, HORIZONTAL_ALIGNMENT_LEFT, true)
		l_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l_title := _make_lbl(str(av["title"]), 9, MUTED, HORIZONTAL_ALIGNMENT_LEFT, true)
		l_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_col.add_child(l_name)
		txt_col.add_child(l_title)

		av_grid.add_child(card_btn)
		_avatar_cards[av_id] = {"btn": card_btn, "portrait": p, "accent": av_accent}

	# World selector
	var world_row := HBoxContainer.new()
	world_row.add_theme_constant_override("separation", 6)
	left.add_child(world_row)
	var l_world_hdr := _make_lbl("MUNDO:", 11, MUTED)
	world_row.add_child(l_world_hdr)
	_lobby_row_lbls[0] = l_world_hdr
	for w_def in [
		{"id": "LEGACY", "label": "CAMPO ORIG."},
		{"id": "ARENA", "label": "ARENA 3D"},
		{"id": "PAMPA", "label": "PAMPA"},
		{"id": "FARM", "label": "FAZENDA"},
	]:
		var w_id := str(w_def["id"])
		var b_wd := _make_btn(str(w_def["label"]), Vector2(96, 26), BG_CARD, Color("324b5c"), INK, 10)
		b_wd.pressed.connect(func() -> void:
			_selected_world_id = w_id
			world_selected.emit(w_id)
		)
		world_row.add_child(b_wd)
		_world_btns[w_id] = b_wd

	_world_hint_lbl = _make_lbl("LEGACY • Campo experimental com torre 14m, cabos e árvores", 10, CYAN, HORIZONTAL_ALIGNMENT_LEFT, true)
	left.add_child(_world_hint_lbl)

	# Time presets
	var time_row := HBoxContainer.new()
	time_row.add_theme_constant_override("separation", 6)
	left.add_child(time_row)
	var l_time_hdr := _make_lbl("TEMPO:", 11, MUTED)
	time_row.add_child(l_time_hdr)
	_lobby_row_lbls[2] = l_time_hdr
	var presets := [
		{"sec": 120, "label": "CLÁSSICO (2:00)"},
		{"sec": 90, "label": "TURBO (1:30)"},
		{"sec": 150, "label": "LIVRE (2:30)"},
	]
	for pr in presets:
		var sec := int(pr["sec"])
		var b_t := _make_btn(str(pr["label"]), Vector2(118, 28), BG_CARD, Color("324b5c"), INK, 10)
		b_t.pressed.connect(func() -> void:
			_selected_limit_s = float(sec)
			time_limit_selected.emit(float(sec))
		)
		time_row.add_child(b_t)
		_time_btns[sec] = b_t

	# Wind profile presets
	var wind_row := HBoxContainer.new()
	wind_row.add_theme_constant_override("separation", 5)
	left.add_child(wind_row)
	var l_wind_hdr := _make_lbl("VENTO:", 11, MUTED)
	wind_row.add_child(l_wind_hdr)
	_lobby_row_lbls[3] = l_wind_hdr
	for wp_def in [
		{"id": "CALMO", "label": "CALMO"},
		{"id": "BRISA", "label": "BRISA"},
		{"id": "MODERADO", "label": "MOD."},
		{"id": "FORTE", "label": "FORTE"},
		{"id": "ALEATORIO", "label": "ALEATÓRIO"},
	]:
		var wp_id := str(wp_def["id"])
		var b_w := _make_btn(str(wp_def["label"]), Vector2(74, 26), BG_CARD, Color("324b5c"), INK, 10)
		b_w.pressed.connect(func() -> void:
			wind_profile_selected.emit(wp_id)
		)
		wind_row.add_child(b_w)
		_wind_btns[wp_id] = b_w

	# Gust presets
	var gust_row := HBoxContainer.new()
	gust_row.add_theme_constant_override("separation", 5)
	left.add_child(gust_row)
	var l_gust_hdr := _make_lbl("RAJADAS:", 11, MUTED)
	gust_row.add_child(l_gust_hdr)
	_lobby_row_lbls[4] = l_gust_hdr
	for gm_def in [
		{"id": 0, "label": "OFF"},
		{"id": 1, "label": "SUAVES"},
		{"id": 2, "label": "FORTES"},
		{"id": 3, "label": "ALEATÓRIAS"},
	]:
		var gm_id := int(gm_def["id"])
		var b_g := _make_btn(str(gm_def["label"]), Vector2(90, 26), BG_CARD, Color("324b5c"), INK, 10)
		b_g.pressed.connect(func() -> void:
			gust_mode_selected.emit(gm_id)
		)
		gust_row.add_child(b_g)
		_gust_btns[gm_id] = b_g

	# Primary PLAY button
	_btn_play = _make_btn("▶  JOGAR COM FALCON", Vector2(0, 40), Color("0e3a2f"), GREEN, Color.WHITE, 15)
	_btn_play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_play.pressed.connect(func() -> void:
		blur_text_input()
		play_requested.emit(_selected_limit_s)
	)
	left.add_child(_btn_play)

	# Right column: Mini Hall of Fame
	var right_card := PanelContainer.new()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.add_theme_stylebox_override("panel", _make_box_style(BG_CARD, Color("2b485c"), 1, 10))
	body.add_child(right_card)

	var right_col := VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 8)
	right_card.add_child(right_col)

	var rh := HBoxContainer.new()
	right_col.add_child(rh)
	var rh_lbl := _make_lbl("🏆 HALL DE PONTUAÇÃO — TOP 4", 13, GOLD)
	rh_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rh.add_child(rh_lbl)
	var btn_top10 := _make_btn("VER TOP 10", Vector2(92, 24), Color("162736"), GOLD, GOLD, 10)
	btn_top10.pressed.connect(func() -> void:
		open_hall()
	)
	rh.add_child(btn_top10)

	_lobby_hall_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lobby_hall_list.add_theme_constant_override("separation", 4)
	right_col.add_child(_lobby_hall_list)

	_lobby_stats_lbl = _make_lbl("PARTIDAS: 0  •  SEU RECORDE: 0 PTS", 11, CYAN, HORIZONTAL_ALIGNMENT_LEFT, true)
	right_col.add_child(_lobby_stats_lbl)

	# Multiplayer Room Box (N Players)
	var mp_box := PanelContainer.new()
	mp_box.add_theme_stylebox_override("panel", _make_box_style(Color("091722"), Color("2e5066"), 1, 8))
	right_col.add_child(mp_box)

	var mp_col := VBoxContainer.new()
	mp_col.add_theme_constant_override("separation", 5)
	mp_box.add_child(mp_col)

	var mp_hdr := HBoxContainer.new()
	mp_hdr.add_theme_constant_override("separation", 6)
	mp_col.add_child(mp_hdr)
	var mp_title := _make_lbl("🌐 SALA MULTIPLAYER (N PLAYERS)", 11, CYAN, HORIZONTAL_ALIGNMENT_LEFT, true)
	mp_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mp_hdr.add_child(mp_title)
	_mp_code_badge = _make_lbl("SOLO", 11, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	mp_hdr.add_child(_mp_code_badge)

	var mp_le_style := _make_box_style(Color("0b1721"), Color("3b5769"), 1, 6)
	mp_le_style.content_margin_top = 3
	mp_le_style.content_margin_bottom = 3
	var mp_le_focus := mp_le_style.duplicate()
	mp_le_focus.border_color = CYAN

	var srv_row := HBoxContainer.new()
	srv_row.add_theme_constant_override("separation", 6)
	mp_col.add_child(srv_row)
	srv_row.add_child(_make_lbl("HOST:", 10, MUTED))
	_mp_server_input.text = "http://127.0.0.1:8796"
	_mp_server_input.placeholder_text = "http://IP:8796"
	_mp_server_input.custom_minimum_size = Vector2(100, 26)
	_mp_server_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_server_input.add_theme_stylebox_override("normal", mp_le_style)
	_mp_server_input.add_theme_stylebox_override("focus", mp_le_focus)
	_mp_server_input.add_theme_color_override("font_color", INK)
	_mp_server_input.add_theme_font_size_override("font_size", 11)
	srv_row.add_child(_mp_server_input)

	_btn_mp_create = _make_btn("CRIAR SALA", Vector2(80, 26), Color("0e3a2f"), GREEN, GREEN, 10)
	_btn_mp_create.pressed.connect(func() -> void:
		blur_text_input()
		mp_create_room_requested.emit(_mp_server_input.text)
	)
	srv_row.add_child(_btn_mp_create)

	_btn_mp_copy = _make_btn("COPIAR", Vector2(54, 26), Color("162736"), GOLD, GOLD, 10)
	_btn_mp_copy.visible = false
	_btn_mp_copy.pressed.connect(func() -> void:
		var mp_snap: Dictionary = _last_snap.get("mp", {})
		var c_str := str(mp_snap.get("room_code", ""))
		if not c_str.is_empty():
			DisplayServer.clipboard_set(c_str)
	)
	srv_row.add_child(_btn_mp_copy)

	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 6)
	mp_col.add_child(join_row)
	_mp_code_input.max_length = 8
	_mp_code_input.placeholder_text = "CÓDIGO (EX: ABC123)"
	_mp_code_input.custom_minimum_size = Vector2(92, 26)
	_mp_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_code_input.add_theme_stylebox_override("normal", mp_le_style)
	_mp_code_input.add_theme_stylebox_override("focus", mp_le_focus)
	_mp_code_input.add_theme_color_override("font_color", INK)
	_mp_code_input.add_theme_font_size_override("font_size", 11)
	_mp_code_input.text_submitted.connect(func(_txt: String) -> void:
		blur_text_input()
		mp_join_room_requested.emit(_mp_server_input.text, _mp_code_input.text)
	)
	join_row.add_child(_mp_code_input)

	_btn_mp_join = _make_btn("ENTRAR", Vector2(60, 26), Color("112e3d"), CYAN, CYAN, 10)
	_btn_mp_join.pressed.connect(func() -> void:
		blur_text_input()
		mp_join_room_requested.emit(_mp_server_input.text, _mp_code_input.text)
	)
	join_row.add_child(_btn_mp_join)

	_btn_mp_leave = _make_btn("SAIR SALA", Vector2(66, 26), Color("36181f"), RED, RED, 10)
	_btn_mp_leave.visible = false
	_btn_mp_leave.pressed.connect(func() -> void:
		mp_leave_room_requested.emit()
	)
	join_row.add_child(_btn_mp_leave)

	_mp_status_lbl = _make_lbl("SOLO • Crie ou entre com um código", 10, MUTED, HORIZONTAL_ALIGNMENT_LEFT, true)
	mp_col.add_child(_mp_status_lbl)

	# Footer
	var ftr := HBoxContainer.new()
	ftr.alignment = BoxContainer.ALIGNMENT_END
	ftr.add_theme_constant_override("separation", 8)
	root.add_child(ftr)

	_btn_train = _make_btn("🎓 TREINAR NESTE MUNDO", Vector2(156, 30), Color("112e3d"), CYAN, CYAN, 11)
	_btn_train.pressed.connect(func() -> void:
		blur_text_input()
		train_in_world_requested.emit(_selected_world_id)
	)
	ftr.add_child(_btn_train)

	_btn_continue = _make_btn("CONTINUAR VOO", Vector2(126, 30), Color("123244"), CYAN, CYAN, 11)
	_btn_continue.visible = false
	_btn_continue.pressed.connect(func() -> void:
		resume_requested.emit()
	)
	ftr.add_child(_btn_continue)

	_btn_exit = _make_btn("SAIR DO MODO GAME", Vector2(142, 30), Color("36181f"), RED, RED, 11)
	_btn_exit.pressed.connect(func() -> void:
		exit_game_requested.emit()
	)
	ftr.add_child(_btn_exit)

	_lobby_tip_lbl = _make_lbl("Escolha um Mundo para treinar ou jogar!", 11, MUTED, HORIZONTAL_ALIGNMENT_CENTER, true)
	root.add_child(_lobby_tip_lbl)

func _build_hall_panel() -> void:
	_hall_panel.add_theme_stylebox_override("panel", _make_box_style(BG_PANEL, GOLD, 2, 14))
	_hall_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_hall_panel.clip_contents = true
	add_child(_hall_panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	_hall_panel.add_child(root)

	var hdr := HBoxContainer.new()
	root.add_child(hdr)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title_box)
	title_box.add_child(_make_lbl("🏆 HALL DE PONTUAÇÃO — TOP 10 PILOTOS", 20, GOLD, HORIZONTAL_ALIGNMENT_LEFT, true))
	title_box.add_child(_make_lbl("CIRCUITO 3D FLIGHT LAB  •  RANKING PERSISTENTE LOCAL", 11, MUTED, HORIZONTAL_ALIGNMENT_LEFT, true))

	var btn_back_top := _make_btn("✕ FECHAR", Vector2(96, 30), Color("162736"), Color("4b697b"), INK, 11)
	btn_back_top.pressed.connect(func() -> void:
		close_hall()
	)
	hdr.add_child(btn_back_top)

	# Table header
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 8)
	root.add_child(th)
	for col_def in [
		["POS", 42], ["AVATAR", 46], ["PILOTO", 130], ["MUNDO", 74], ["MEDALHA", 98],
		["OBJ.", 62], ["FOTOS", 56], ["TEMPO", 74], ["PONTOS", 96],
	]:
		var l := _make_lbl(str(col_def[0]), 11, MUTED)
		l.custom_minimum_size = Vector2(float(col_def[1]), 20)
		if str(col_def[0]) == "PILOTO":
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		th.add_child(l)

	var list_panel := PanelContainer.new()
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_panel.add_theme_stylebox_override("panel", _make_box_style(BG_CARD, Color("2b485c"), 1, 10))
	root.add_child(list_panel)

	_hall_rows_box.add_theme_constant_override("separation", 4)
	list_panel.add_child(_hall_rows_box)

	var ftr := HBoxContainer.new()
	ftr.add_theme_constant_override("separation", 10)
	root.add_child(ftr)

	_btn_reset_hall = _make_btn("RESTAURAR PLACAR", Vector2(150, 32), Color("331920"), RED, RED, 11)
	_btn_reset_hall.pressed.connect(_on_reset_hall_pressed)
	ftr.add_child(_btn_reset_hall)

	var hall_spacer := Control.new()
	hall_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ftr.add_child(hall_spacer)

	var btn_back := _make_btn("← VOLTAR", Vector2(120, 32), Color("162736"), CYAN, CYAN, 12)
	btn_back.pressed.connect(func() -> void:
		close_hall()
	)
	ftr.add_child(btn_back)

	_btn_hall_play = _make_btn("▶ JOGAR AGORA", Vector2(162, 32), Color("0e3a2f"), GREEN, Color.WHITE, 13)
	_btn_hall_play.pressed.connect(func() -> void:
		showing_hall = false
		play_requested.emit(_selected_limit_s)
	)
	ftr.add_child(_btn_hall_play)

	_hall_rc_lbl = _make_lbl("RC 2: Foto / Dial R → Jogar  •  Dial R ← Voltar  •  2 Dials / C2: Criar Sala", 11, CYAN, HORIZONTAL_ALIGNMENT_CENTER, true)
	root.add_child(_hall_rc_lbl)

func _build_results_panel() -> void:
	_results_panel.add_theme_stylebox_override("panel", _make_box_style(BG_PANEL, GOLD, 2, 14))
	_results_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_results_panel.clip_contents = true
	add_child(_results_panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	_results_panel.add_child(root)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	root.add_child(hdr)
	_res_banner_lbl = _make_lbl("★ MISSÃO CONCLUÍDA! ★", 22, GOLD, HORIZONTAL_ALIGNMENT_LEFT, true)
	_res_banner_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_res_banner_lbl)
	_res_badge_lbl = _make_lbl("", 12, GREEN, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_res_badge_lbl.custom_minimum_size = Vector2(210, 0)
	hdr.add_child(_res_badge_lbl)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	root.add_child(body)

	# Left breakdown
	var left_card := PanelContainer.new()
	left_card.custom_minimum_size = Vector2(360, 0)
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_card.size_flags_stretch_ratio = 0.95
	left_card.add_theme_stylebox_override("panel", _make_box_style(BG_CARD, Color("2b485c"), 1, 10))
	body.add_child(left_card)

	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 8)
	left_card.add_child(left_col)

	var pilot_row := HBoxContainer.new()
	pilot_row.add_theme_constant_override("separation", 12)
	left_col.add_child(pilot_row)

	_res_portrait.custom_minimum_size = Vector2(64, 64)
	pilot_row.add_child(_res_portrait)

	var p_info := VBoxContainer.new()
	p_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pilot_row.add_child(p_info)
	_res_pilot_lbl = _make_lbl("FALCON", 15, INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	p_info.add_child(_res_pilot_lbl)

	_res_medal_box.add_theme_stylebox_override("panel", _make_box_style(Color("2b2009"), GOLD, 1, 8))
	p_info.add_child(_res_medal_box)
	_res_medal_lbl = _make_lbl("MEDALHA OURO", 13, GOLD, HORIZONTAL_ALIGNMENT_CENTER, true)
	_res_medal_box.add_child(_res_medal_lbl)

	_res_breakdown_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_res_breakdown_box.add_theme_constant_override("separation", 5)
	left_col.add_child(_res_breakdown_box)

	# Right Hall preview
	var right_card := PanelContainer.new()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.size_flags_stretch_ratio = 1.05
	right_card.add_theme_stylebox_override("panel", _make_box_style(BG_CARD, Color("2b485c"), 1, 10))
	body.add_child(right_card)

	var right_col := VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 8)
	right_card.add_child(right_col)
	right_col.add_child(_make_lbl("🏆 HALL DE PONTUAÇÃO — CLASSIFICAÇÃO", 13, GOLD, HORIZONTAL_ALIGNMENT_LEFT, true))
	_res_hall_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_res_hall_list.add_theme_constant_override("separation", 5)
	right_col.add_child(_res_hall_list)

	# Actions
	var act_row := HBoxContainer.new()
	act_row.alignment = BoxContainer.ALIGNMENT_CENTER
	act_row.add_theme_constant_override("separation", 8)
	root.add_child(act_row)

	_btn_retry = _make_btn("↻  JOGAR NOVAMENTE", Vector2(172, 38), Color("0e3a2f"), GREEN, Color.WHITE, 13)
	_btn_retry.pressed.connect(func() -> void:
		play_requested.emit(_selected_limit_s)
	)
	act_row.add_child(_btn_retry)

	_btn_res_room = _make_btn("🌐 CRIAR SALA", Vector2(144, 38), Color("0e3a2f"), GREEN, GREEN, 11)
	_btn_res_room.pressed.connect(func() -> void:
		mp_create_room_requested.emit(_mp_server_input.text)
	)
	act_row.add_child(_btn_res_room)

	_btn_res_swap = _make_btn("👤 TROCAR AVATAR", Vector2(144, 38), Color("162736"), CYAN, CYAN, 11)
	_btn_res_swap.pressed.connect(func() -> void:
		menu_toggled.emit()
	)
	act_row.add_child(_btn_res_swap)

	_btn_res_hall = _make_btn("🏆 HALL COMPLETO", Vector2(136, 38), Color("1f2937"), GOLD, GOLD, 11)
	_btn_res_hall.pressed.connect(func() -> void:
		open_hall()
	)
	act_row.add_child(_btn_res_hall)

	_btn_res_exit = _make_btn("SAIR DO MODO GAME", Vector2(134, 38), Color("36181f"), RED, RED, 11)
	_btn_res_exit.pressed.connect(func() -> void:
		exit_game_requested.emit()
	)
	act_row.add_child(_btn_res_exit)

	_res_rc_lbl = _make_lbl("RC 2: Stick ←→ escolhe · Dial R → confirma · 2 Dials / C2: Criar Sala", 11, CYAN, HORIZONTAL_ALIGNMENT_CENTER, true)
	root.add_child(_res_rc_lbl)

func _build_hud_strip() -> void:
	_hud_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_strip.add_theme_constant_override("separation", 6)
	add_child(_hud_strip)

	var btn_menu := _make_btn("MENU (F4)", Vector2(96, 28), Color(0.04, 0.08, 0.12, 0.90), CYAN, CYAN, 11)
	btn_menu.pressed.connect(func() -> void:
		menu_toggled.emit()
	)
	_hud_strip.add_child(btn_menu)

	var btn_hall := _make_btn("🏆 HALL (F5)", Vector2(102, 28), Color(0.08, 0.07, 0.03, 0.90), GOLD, GOLD, 11)
	btn_hall.pressed.connect(func() -> void:
		hall_toggled.emit()
	)
	_hud_strip.add_child(btn_hall)

func _fit_panel(panel: PanelContainer, target_w: float, target_h: float, margin_x: float = 24.0, margin_y: float = 24.0) -> void:
	var w := size.x
	var h := size.y
	var max_w := maxf(200.0, w - margin_x)
	var max_h := maxf(200.0, h - margin_y)
	var min_sz := panel.get_combined_minimum_size()
	var pw := clampf(target_w, minf(min_sz.x, max_w), max_w)
	var ph := clampf(target_h, minf(min_sz.y, max_h), max_h)
	panel.position = Vector2(maxf(10.0, (w - pw) * 0.5), maxf(10.0, (h - ph) * 0.5))
	panel.size = Vector2(pw, ph)

func _layout() -> void:
	var w := size.x
	var h := size.y
	if w < 800.0 or h < 450.0:
		_hide_all_views()
		return
	_fit_panel(_lobby_panel, minf(960.0, w - 24.0), minf(644.0, h - 20.0), 20.0, 20.0)
	_fit_panel(_hall_panel, minf(920.0, w - 24.0), minf(560.0, h - 24.0), 24.0, 24.0)
	_fit_panel(_results_panel, minf(920.0, w - 24.0), minf(540.0, h - 24.0), 24.0, 24.0)

	_hud_strip.position = Vector2(minf(w * 0.5 + 228.0, w - 220.0), 62.0)

func _hide_all_views() -> void:
	_backdrop.visible = false
	_lobby_panel.visible = false
	_hall_panel.visible = false
	_results_panel.visible = false
	_hud_strip.visible = false

func _on_reset_hall_pressed() -> void:
	if not _confirm_reset:
		_confirm_reset = true
		_confirm_reset_timer = 4.0
		_refresh_reset_button()
		return
	_confirm_reset = false
	_confirm_reset_timer = 0.0
	_refresh_reset_button()
	hall_reset_requested.emit()

func _refresh_reset_button() -> void:
	if _confirm_reset:
		_btn_reset_hall.text = "CONFIRMAR RESET?"
		_style_btn(_btn_reset_hall, Color("661b24"), Color("ff9e9e"), Color.WHITE, 11, 2)
	else:
		_btn_reset_hall.text = "RESTAURAR PLACAR"
		_style_btn(_btn_reset_hall, Color("331920"), RED, RED, 11, 1)

func is_modal_open() -> bool:
	if showing_hall:
		return true
	var g: Dictionary = _last_snap.get("game", {})
	var ph := str(g.get("phase", "INACTIVE"))
	if ph == "LOBBY" or ph == "RESULTS":
		return true
	return false

func is_text_editing() -> bool:
	return _lobby_panel.visible and (_name_input.has_focus() or _mp_server_input.has_focus() or _mp_code_input.has_focus())

func blur_text_input() -> void:
	if _name_input.has_focus():
		_name_input.release_focus()
	if _mp_server_input.has_focus():
		_mp_server_input.release_focus()
	if _mp_code_input.has_focus():
		_mp_code_input.release_focus()

func open_hall() -> void:
	blur_text_input()
	showing_hall = true
	_confirm_reset = false
	_refresh_reset_button()
	_last_render_key = ""

func close_hall() -> void:
	showing_hall = false
	_confirm_reset = false
	_refresh_reset_button()
	_last_render_key = ""

func close_all() -> void:
	blur_text_input()
	showing_hall = false
	_confirm_reset = false
	_hide_all_views()
	_last_render_key = ""

func trigger_primary_action() -> void:
	if showing_hall:
		close_hall()
		play_requested.emit(_selected_limit_s)
		return
	var g: Dictionary = _last_snap.get("game", {})
	var ph := str(g.get("phase", "INACTIVE"))
	if ph == "LOBBY" or ph == "RESULTS":
		blur_text_input()
		play_requested.emit(_selected_limit_s)

func handle_escape() -> void:
	if is_text_editing():
		blur_text_input()
		return
	if showing_hall:
		close_hall()
		return
	var g: Dictionary = _last_snap.get("game", {})
	var ph := str(g.get("phase", "INACTIVE"))
	if ph == "LOBBY" and bool(g.get("started", false)) and not bool(g.get("finished", false)):
		resume_requested.emit()
	elif ph == "LOBBY" or ph == "RESULTS":
		exit_game_requested.emit()

func _cycle_in_list(list_vals: Array, cur_val: Variant, step: int) -> Variant:
	var idx := list_vals.find(cur_val)
	if idx < 0:
		idx = 0
	return list_vals[posmod(idx + step, list_vals.size())]

func _apply_lobby_rc_delta(dx: int) -> void:
	var g: Dictionary = _last_snap.get("game", {})
	match _rc_lobby_row:
		0:
			var next_w := str(_cycle_in_list(RC_WORLD_ORDER, _selected_world_id, dx))
			_selected_world_id = next_w
			world_selected.emit(next_w)
		1:
			var av_ids: Array[String] = []
			for av in GameAvatars.get_all():
				av_ids.append(str(av["id"]))
			var cur_av := str(g.get("avatar_id", "falcon"))
			avatar_selected.emit(str(_cycle_in_list(av_ids, cur_av, dx)))
		2:
			var next_t := int(_cycle_in_list(RC_TIME_ORDER, int(roundf(_selected_limit_s)), dx))
			_selected_limit_s = float(next_t)
			time_limit_selected.emit(float(next_t))
		3:
			var cur_wp := str(g.get("wind_profile", "ALEATORIO"))
			wind_profile_selected.emit(str(_cycle_in_list(RC_WIND_ORDER, cur_wp, dx)))
		4:
			var cur_gm := int(g.get("gust_mode", 3))
			gust_mode_selected.emit(posmod(cur_gm + dx, 4))
		5:
			_rc_lobby_action = posmod(_rc_lobby_action + dx, 5)
	_last_render_key = ""

func _confirm_lobby_rc() -> void:
	blur_text_input()
	if _rc_lobby_row < 5:
		play_requested.emit(_selected_limit_s)
		return
	var mp_in := bool(_last_snap.get("mp", {}).get("in_room", false))
	match _rc_lobby_action:
		0:
			play_requested.emit(_selected_limit_s)
		1:
			if mp_in:
				mp_leave_room_requested.emit()
			else:
				mp_create_room_requested.emit(_mp_server_input.text)
		2:
			train_in_world_requested.emit(_selected_world_id)
		3:
			open_hall()
		_:
			exit_game_requested.emit()

func _confirm_results_rc() -> void:
	match _rc_res_action:
		0:
			play_requested.emit(_selected_limit_s)
		1:
			mp_create_room_requested.emit(_mp_server_input.text)
		2:
			menu_toggled.emit()
		3:
			open_hall()
		_:
			exit_game_requested.emit()

func confirm_rc2_current() -> void:
	if showing_hall:
		trigger_primary_action()
	elif _lobby_panel.visible:
		_confirm_lobby_rc()
	elif _results_panel.visible:
		_confirm_results_rc()

func cancel_rc2_current() -> void:
	nav_back.emit()
	if showing_hall:
		close_hall()
	elif _results_panel.visible:
		menu_toggled.emit()
	elif _lobby_panel.visible:
		handle_escape()

func handle_rc2_nav(dt: float, axes: Vector4, dials: Vector2, rc_fresh: bool) -> void:
	var modal := is_modal_open()
	if not modal or not rc_fresh:
		_rc_was_modal = modal
		return
	if not _rc_was_modal:
		_rc_was_modal = true
		_rc_wait_neutral = true
		_rc_nav_dir = Vector2i.ZERO
		_rc_nav_hold_t = 0.0
		_rc_nav_repeated = false
		_rc_dial_l_prev = 0
		_rc_dial_r_prev = 0
	if _rc_wait_neutral:
		if absf(dials.x) < 0.35 and absf(dials.y) < 0.35 and absf(axes.x) < 0.35 and absf(axes.y) < 0.35:
			_rc_wait_neutral = false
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
	var step_dx := 0
	var step_dy := 0
	if cur_dir == Vector2i.ZERO:
		_rc_nav_dir = Vector2i.ZERO
		_rc_nav_hold_t = 0.0
		_rc_nav_repeated = false
	elif cur_dir != _rc_nav_dir:
		_rc_nav_dir = cur_dir
		_rc_nav_hold_t = 0.0
		_rc_nav_repeated = false
		step_dx = cur_dir.x
		step_dy = cur_dir.y
	else:
		_rc_nav_hold_t += dt
		var wait_s := 0.16 if _rc_nav_repeated else 0.28
		if _rc_nav_hold_t >= wait_s:
			_rc_nav_hold_t = 0.0
			_rc_nav_repeated = true
			step_dx = cur_dir.x
			step_dy = cur_dir.y

	var dl := 1 if dials.x >= 0.70 else (-1 if dials.x <= -0.70 else 0)
	if dl != 0 and dl != _rc_dial_l_prev and step_dx == 0:
		step_dx = dl
	_rc_dial_l_prev = dl

	if _lobby_panel.visible:
		if step_dy != 0:
			_rc_lobby_row = posmod(_rc_lobby_row + step_dy, 6)
			_last_render_key = ""
			nav_moved.emit()
		if step_dx != 0:
			_apply_lobby_rc_delta(step_dx)
			if _rc_lobby_row == 5:
				nav_moved.emit()
	elif _results_panel.visible:
		if step_dx != 0:
			_rc_res_action = posmod(_rc_res_action + step_dx, 5)
			_last_render_key = ""
			nav_moved.emit()

	var dr := 1 if dials.y >= 0.70 else (-1 if dials.y <= -0.70 else 0)
	if dr != 0 and dr != _rc_dial_r_prev:
		_rc_dial_r_prev = dr
		if dr > 0:
			confirm_rc2_current()
		else:
			cancel_rc2_current()
		return
	_rc_dial_r_prev = dr

func _medal_color(medal: String) -> Color:
	match medal:
		"OURO":
			return GOLD
		"PRATA":
			return SILVER
		"BRONZE":
			return BRONZE
		_:
			return CYAN

func _format_secs(seconds: float) -> String:
	var total := maxi(0, int(roundf(seconds)))
	return "%02d:%02d" % [int(total / 60), total % 60]

func _clear_children(container: Control) -> void:
	for ch in container.get_children():
		container.remove_child(ch)
		ch.queue_free()

func _short_world_tag(world_id: String) -> String:
	match world_id.strip_edges().to_upper():
		"ARENA":
			return "ARN"
		"PAMPA":
			return "PMP"
		"FARM":
			return "FRM"
		_:
			return "LEG"

func _build_hall_row(rank: int, entry: Dictionary, is_highlighted: bool, compact: bool) -> PanelContainer:
	var row_panel := PanelContainer.new()
	var rank_col := GOLD if rank == 1 else (SILVER if rank == 2 else (BRONZE if rank == 3 else MUTED))
	var border_col := GREEN if is_highlighted else (rank_col if rank <= 3 and not compact else Color("243b4b"))
	var bg_col := Color("103029") if is_highlighted else Color(0.05, 0.09, 0.13, 0.90)
	var st := _make_box_style(bg_col, border_col, 2 if is_highlighted else 1, 8)
	st.content_margin_left = 8
	st.content_margin_right = 8
	st.content_margin_top = 4 if compact else 5
	st.content_margin_bottom = 4 if compact else 5
	row_panel.add_theme_stylebox_override("panel", st)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	row_panel.add_child(h)

	var l_rank := _make_lbl("#%d" % rank, 12 if compact else 13, rank_col)
	l_rank.custom_minimum_size = Vector2(30 if compact else 42, 0)
	h.add_child(l_rank)

	var p := AvatarPortrait.new()
	p.custom_minimum_size = Vector2(24, 24) if compact else Vector2(30, 30)
	p.set_avatar(str(entry.get("avatar_id", "falcon")), is_highlighted)
	var p_wrap := CenterContainer.new()
	p_wrap.custom_minimum_size = Vector2(28 if compact else 46, 26 if compact else 30)
	p_wrap.add_child(p)
	h.add_child(p_wrap)

	var pname := str(entry.get("player_name", "PILOTO"))
	if is_highlighted:
		pname += "  ★"
	elif bool(entry.get("is_seed", false)):
		pname += " [REF]"
	var l_name := _make_lbl(pname, 12, GREEN if is_highlighted else INK)
	l_name.custom_minimum_size = Vector2(110 if compact else 130, 0)
	l_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l_name.clip_text = true
	h.add_child(l_name)

	var w_id := str(entry.get("world_id", "LEGACY")).strip_edges().to_upper()
	if w_id.is_empty():
		w_id = "LEGACY"
	var l_world := _make_lbl(_short_world_tag(w_id) if compact else w_id, 9 if compact else 10, CYAN if w_id != "LEGACY" else MUTED)
	l_world.custom_minimum_size = Vector2(32 if compact else 74, 0)
	h.add_child(l_world)

	var med := str(entry.get("medal", "CONCLUÍDO"))
	var l_med := _make_lbl(med, 10 if compact else 11, _medal_color(med))
	l_med.custom_minimum_size = Vector2(64 if compact else 98, 0)
	h.add_child(l_med)

	var cps_txt := "%d/%d" % [int(entry.get("checkpoints", 0)), int(entry.get("total_cp", 5))]
	var l_cps := _make_lbl(cps_txt, 11, MUTED)
	l_cps.custom_minimum_size = Vector2(34 if compact else 62, 0)
	h.add_child(l_cps)

	if not compact:
		var l_ph := _make_lbl("%d" % int(entry.get("photos", 0)), 11, CYAN)
		l_ph.custom_minimum_size = Vector2(56, 0)
		h.add_child(l_ph)

		var l_tm := _make_lbl("%.1fs" % float(entry.get("elapsed_s", 0.0)), 11, MUTED)
		l_tm.custom_minimum_size = Vector2(74, 0)
		h.add_child(l_tm)

	var l_sc := _make_lbl("%d" % int(entry.get("score", 0)), 13 if compact else 14, GOLD if rank == 1 else INK, HORIZONTAL_ALIGNMENT_RIGHT)
	l_sc.custom_minimum_size = Vector2(56 if compact else 96, 0)
	h.add_child(l_sc)

	return row_panel

func _populate_hall_list(container: VBoxContainer, entries: Array, highlight_id: String, limit: int, compact: bool) -> void:
	_clear_children(container)
	if entries.is_empty():
		container.add_child(_make_lbl("Nenhum registro ainda — faça seu primeiro voo!", 12, MUTED))
		return
	var count := mini(limit, entries.size())
	for i in range(count):
		var item: Variant = entries[i]
		if item is Dictionary:
			var eid := str(item.get("id", ""))
			var is_hi := (not highlight_id.is_empty()) and (eid == highlight_id)
			container.add_child(_build_hall_row(i + 1, item, is_hi, compact))

func _add_breakdown_row(label: String, value: String, col: Color = INK, bold_px: int = 12) -> void:
	var row := HBoxContainer.new()
	var l_k := _make_lbl(label, bold_px, MUTED if bold_px <= 12 else col)
	l_k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var l_v := _make_lbl(value, bold_px, col, HORIZONTAL_ALIGNMENT_RIGHT)
	row.add_child(l_k)
	row.add_child(l_v)
	_res_breakdown_box.add_child(row)

func update_state(snap: Dictionary) -> void:
	_last_snap = snap
	var w := size.x
	var h := size.y
	if w < 800.0 or h < 450.0:
		_hide_all_views()
		return

	var g: Dictionary = snap.get("game", {})
	var m: Dictionary = snap.get("mission", {})
	var game_active := bool(g.get("active", false))
	var mission_active := bool(m.get("active", false))
	var ph := str(g.get("phase", "INACTIVE"))
	var ui_active := game_active or mission_active or ph == "LOBBY" or ph == "RESULTS"

	if not ui_active and not showing_hall:
		_hide_all_views()
		return

	var modal := is_modal_open()
	_backdrop.visible = modal
	_hall_panel.visible = showing_hall
	_lobby_panel.visible = (not showing_hall) and ui_active and ph == "LOBBY"
	_results_panel.visible = (not showing_hall) and ui_active and ph == "RESULTS"
	_hud_strip.visible = (not showing_hall) and ui_active and ph == "PLAYING" and w >= 1060.0

	var av_id := str(g.get("avatar_id", "falcon"))
	var p_name := str(g.get("player_name", "FALCON"))
	var limit_s := float(g.get("time_limit_s", _selected_limit_s))
	_selected_limit_s = limit_s
	var hall_rev := int(g.get("hall_revision", 0))
	var sc := int(m.get("score", g.get("score", 0))) if mission_active else int(g.get("score", 0))
	var out_str := str(g.get("outcome", ""))
	var started_flag := bool(m.get("started", false)) if mission_active else bool(g.get("started", false))
	var finished_flag := bool(m.get("finished", false)) if mission_active else bool(g.get("finished", false))
	var w_prof := str(g.get("wind_profile", "ALEATORIO"))
	var g_mode := int(g.get("gust_mode", 3))
	var wid := str(g.get("selected_world_id", snap.get("world_id", "LEGACY")))
	_selected_world_id = wid
	var src_str := str(snap.get("source", "RC2"))
	var snd_muted := bool(snap.get("sound_muted", false))
	var mus_on := bool(snap.get("music_enabled", true))
	var mp: Dictionary = snap.get("mp", {})
	var mp_in_room := bool(mp.get("in_room", false))
	var mp_code := str(mp.get("room_code", ""))
	var mp_peers := int(mp.get("peer_count", 0))
	var mp_status := str(mp.get("status_text", "SOLO"))

	var key := "%s|%s|%s|%d|%d|%d|%s|%s|%s|%s|%d|%s|%d|%d|%d|%s|%s|%s|%s|%s|%d|%s" % [
		ph, str(showing_hall), av_id, int(limit_s), hall_rev, sc, out_str, str(started_flag), str(finished_flag), w_prof, g_mode, wid, _rc_lobby_row, _rc_lobby_action, _rc_res_action, src_str, str(snd_muted), str(mus_on), str(mp_in_room), mp_code, mp_peers, mp_status
	]
	if key == _last_render_key:
		return
	_last_render_key = key

	_btn_lobby_music.text = "♪ MÚSICA: ON" if mus_on else "♪ MÚSICA: OFF"
	_style_btn(_btn_lobby_music, Color("102a24") if mus_on else Color("17232e"), GREEN if mus_on else Color("3b5769"), GREEN if mus_on else MUTED, 11, 1)
	_btn_lobby_sound.text = "🔊 SOM: OFF" if snd_muted else "🔊 SOM: ON"
	_style_btn(_btn_lobby_sound, Color("36181f") if snd_muted else Color("102a24"), RED if snd_muted else GREEN, RED if snd_muted else GREEN, 11, 1)

	if mp_in_room:
		_mp_code_badge.text = "CÓDIGO: %s" % mp_code
		_mp_code_badge.add_theme_color_override("font_color", GOLD)
		_btn_mp_copy.visible = true
		_btn_mp_leave.visible = true
		_mp_status_lbl.text = "%s • Compartilhe o código %s" % [mp_status, mp_code]
		_mp_status_lbl.add_theme_color_override("font_color", GREEN)
	else:
		_mp_code_badge.text = "SOLO"
		_mp_code_badge.add_theme_color_override("font_color", MUTED)
		_btn_mp_copy.visible = false
		_btn_mp_leave.visible = false
		_mp_status_lbl.text = mp_status if not mp_status.is_empty() and mp_status != "SOLO" else "SOLO • Crie ou entre com um código"
		_mp_status_lbl.add_theme_color_override("font_color", AMBER if (not mp_status.is_empty() and mp_status != "SOLO") else MUTED)
	var mp_srv := str(mp.get("server_url", ""))
	if not mp_srv.is_empty() and not _mp_server_input.has_focus() and _mp_server_input.text != mp_srv:
		_mp_server_input.text = mp_srv

	var av := GameAvatars.get_by_id(av_id)
	var av_accent: Color = av["accent"]
	var entries: Array = g.get("hall_entries", [])
	var last_rec: Dictionary = g.get("last_record", {})
	var highlight_id := str(last_rec.get("entry_id", ""))

	if _lobby_panel.visible:
		var best_sc := int(g.get("best_score", 0))
		var best_pl := str(g.get("best_player", "—"))
		_lobby_record_lbl.text = "RECORDE: %s • %d PTS" % [best_pl, best_sc]

		_spot_portrait.set_avatar(av_id, true)
		_spot_name_lbl.text = str(av["name"])
		_spot_name_lbl.add_theme_color_override("font_color", av_accent)
		_spot_title_lbl.text = str(av["title"])
		if not _name_input.has_focus() and _name_input.text != p_name:
			_name_input.text = p_name

		for k in _avatar_cards.keys():
			var item: Dictionary = _avatar_cards[k]
			var is_sel := (str(k) == av_id)
			var c_btn: Button = item["btn"]
			var c_port: AvatarPortrait = item["portrait"]
			var c_acc: Color = item["accent"]
			c_port.set_avatar(str(k), is_sel)
			_style_btn(c_btn, Color("122a3b") if is_sel else BG_CARD, c_acc if is_sel else Color("2b485c"), INK, 11, 2 if is_sel else 1)

		for wid_key in _world_btns.keys():
			var wdb: Button = _world_btns[wid_key]
			var active_wd := (str(wid_key) == wid)
			_style_btn(wdb, Color("123244") if active_wd else BG_CARD, GREEN if active_wd else Color("324b5c"), GREEN if active_wd else MUTED, 10, 2 if active_wd else 1)

		var w_hints := {
			"LEGACY": "LEGACY • Campo original (torre 14m, cabos, árvores e 5 anéis)",
			"ARENA": "ARENA • Pista 100x100m limpa para circuitos de velocidade e precisão",
			"PAMPA": "PAMPA • Campo sul-brasileiro com açude, potreiros e 17 bovinos (Cadê o boi?)",
			"FARM": "FAZENDA • 6 parcelas experimentais, galpão e mangueira (Olhar de pesquisador)",
		}
		_world_hint_lbl.text = str(w_hints.get(wid, wid))

		for sec_key in _time_btns.keys():
			var tb: Button = _time_btns[sec_key]
			var active_t := int(roundf(limit_s)) == int(sec_key)
			_style_btn(tb, Color("123244") if active_t else BG_CARD, CYAN if active_t else Color("324b5c"), CYAN if active_t else MUTED, 11, 2 if active_t else 1)

		for wp_key in _wind_btns.keys():
			var wb: Button = _wind_btns[wp_key]
			var active_w := (str(wp_key) == w_prof)
			var w_col := AMBER if str(wp_key) == "ALEATORIO" else CYAN
			_style_btn(wb, Color("123244") if active_w else BG_CARD, w_col if active_w else Color("324b5c"), w_col if active_w else MUTED, 10, 2 if active_w else 1)

		for gm_key in _gust_btns.keys():
			var gb: Button = _gust_btns[gm_key]
			var active_g := (int(gm_key) == g_mode)
			var g_col := AMBER if int(gm_key) >= 2 else GREEN
			_style_btn(gb, Color("123244") if active_g else BG_CARD, g_col if active_g else Color("324b5c"), g_col if active_g else MUTED, 10, 2 if active_g else 1)

		_btn_play.text = "▶  JOGAR COM %s" % str(av["name"])
		_style_btn(_btn_play, Color("0f3a30"), CYAN if (src_str == "RC2" and _rc_lobby_row == 5 and _rc_lobby_action == 0) else av_accent, Color.WHITE, 15, 3 if (src_str == "RC2" and _rc_lobby_row == 5 and _rc_lobby_action == 0) else 2)
		var hi_mp := (src_str == "RC2" and _rc_lobby_row == 5 and _rc_lobby_action == 1)
		_style_btn(_btn_mp_create, Color("0e3a2f"), AMBER if (hi_mp and not mp_in_room) else GREEN, GREEN, 10, 2 if (hi_mp and not mp_in_room) else 1)
		_style_btn(_btn_mp_leave, Color("36181f"), AMBER if (hi_mp and mp_in_room) else RED, RED, 10, 2 if (hi_mp and mp_in_room) else 1)
		_btn_continue.visible = started_flag and not finished_flag
		_style_btn(_btn_train, Color("112e3d"), AMBER if (src_str == "RC2" and _rc_lobby_row == 5 and _rc_lobby_action == 2) else CYAN, CYAN, 11, 2 if (src_str == "RC2" and _rc_lobby_row == 5 and _rc_lobby_action == 2) else 1)
		_style_btn(_btn_exit, Color("36181f"), AMBER if (src_str == "RC2" and _rc_lobby_row == 5 and _rc_lobby_action == 4) else RED, RED, 11, 2 if (src_str == "RC2" and _rc_lobby_row == 5 and _rc_lobby_action == 4) else 1)

		for r_idx in _lobby_row_lbls.keys():
			var rl: Label = _lobby_row_lbls[r_idx]
			rl.add_theme_color_override("font_color", AMBER if (src_str == "RC2" and int(r_idx) == _rc_lobby_row) else MUTED)
		if src_str == "RC2":
			var row_names := ["MUNDO", "AVATAR", "TEMPO", "VENTO", "RAJADAS", "AÇÃO"]
			var mp_act_lbl := ("SAIR SALA (%s)" % mp_code) if mp_in_room else "CRIAR SALA"
			var act_names := ["INICIAR JOGO", mp_act_lbl, "TREINAR AQUI", "VER HALL", "SAIR GAME"]
			var sel_lbl: String = row_names[clampi(_rc_lobby_row, 0, row_names.size() - 1)]
			if _rc_lobby_row == 5:
				sel_lbl = "AÇÃO: " + act_names[clampi(_rc_lobby_action, 0, act_names.size() - 1)]
			_lobby_tip_lbl.text = "RC 2 [%s] • Stick ↑↓ item · ←→ muda · Foto / Dial R → vai · 2 Dials / C2: Sala" % sel_lbl
			_lobby_tip_lbl.add_theme_color_override("font_color", CYAN)
		else:
			_lobby_tip_lbl.text = "Escolha um Mundo para treinar ou jogar! (F10: Criar Sala Online)"
			_lobby_tip_lbl.add_theme_color_override("font_color", MUTED)

		_populate_hall_list(_lobby_hall_list, entries, highlight_id, 4, true)
		var prof: Dictionary = g.get("profile", {})
		_lobby_stats_lbl.text = "PARTIDAS: %d  •  SEU RECORDE: %d PTS" % [
			int(prof.get("runs_count", 0)),
			int(prof.get("best_score", 0)),
		]

	if _hall_panel.visible:
		_populate_hall_list(_hall_rows_box, entries, highlight_id, 10, false)
		_btn_hall_play.text = "▶ JOGAR COM %s" % str(av["name"])

	if _results_panel.visible:
		var is_victory := (out_str == "VICTORY")
		_res_banner_lbl.text = "★ MISSÃO CONCLUÍDA! ★" if is_victory else "⏱ TEMPO ESGOTADO!"
		_res_banner_lbl.add_theme_color_override("font_color", GOLD if is_victory else AMBER)

		var rank := int(last_rec.get("rank", 0))
		var is_rec := bool(last_rec.get("is_new_record", false))
		if is_rec:
			_res_badge_lbl.text = "★ NOVO RECORDE #1! ★"
			_res_badge_lbl.add_theme_color_override("font_color", GOLD)
		elif rank > 0 and rank <= 10:
			_res_badge_lbl.text = "🏆 HALL DA FAMA #%d!" % rank
			_res_badge_lbl.add_theme_color_override("font_color", GREEN)
		else:
			_res_badge_lbl.text = "CLASSIFICAÇÃO FINAL"
			_res_badge_lbl.add_theme_color_override("font_color", MUTED)

		_res_portrait.set_avatar(av_id, true)
		_res_pilot_lbl.text = "%s  (%s)" % [p_name, str(av["name"])]

		var med := str(g.get("medal", "CONCLUÍDO"))
		var med_col := _medal_color(med)
		_res_medal_box.add_theme_stylebox_override("panel", _make_box_style(Color(med_col.r * 0.16, med_col.g * 0.16, med_col.b * 0.16, 0.95), med_col, 1, 8))
		_res_medal_lbl.text = "MEDALHA %s" % med
		_res_medal_lbl.add_theme_color_override("font_color", med_col)

		_clear_children(_res_breakdown_box)
		var run_kind := str(g.get("last_run_kind", "checkpoints"))
		var run_world := str(g.get("last_run_world_id", wid))
		_add_breakdown_row("Mundo", run_world, CYAN)
		if run_kind == "mission":
			_add_breakdown_row("Objetivos (%d/%d)" % [int(g.get("next_cp", 0)), int(g.get("total_cp", 3))], "+%d PTS" % sc, GREEN)
			_add_breakdown_row("Fotos Válidas", "%d" % int(g.get("photos_awarded", 0)), CYAN)
			var col_cnt := int(g.get("collisions_in_run", 0))
			_add_breakdown_row("Colisões", "%d" % col_cnt, RED if col_cnt > 0 else MUTED)
			_add_breakdown_row("Tempo de Voo", "%.1fs" % float(g.get("elapsed_s", 0.0)), MUTED)
			_add_breakdown_row("Posição no Hall", ("#%d" % rank) if rank > 0 else "Fora do Top 10", GOLD if rank == 1 else (GREEN if rank > 0 else MUTED))
			_add_breakdown_row("PONTUAÇÃO TOTAL", "%d PTS" % sc, GOLD, 16)
		else:
			_add_breakdown_row("Checkpoints (%d/%d)" % [int(g.get("next_cp", 0)), int(g.get("total_cp", 5))], "+%d PTS" % int(g.get("cp_pts", 0)), GREEN)
			_add_breakdown_row("Bônus Streak (Máx x%d)" % int(g.get("max_streak", 0)), "+%d PTS" % int(g.get("streak_bonus_pts", 0)), AMBER)
			_add_breakdown_row("Fotos Bônus (%d/4)" % int(g.get("photos_awarded", 0)), "+%d PTS" % int(g.get("photo_pts", 0)), CYAN)
			_add_breakdown_row("Pouso Home Pad", "+%d PTS" % int(g.get("landing_bonus_pts", 0)), GREEN)
			_add_breakdown_row("Bônus de Tempo", "+%d PTS" % int(g.get("time_bonus_pts", 0)), CYAN)
			var col_pen := int(g.get("collision_penalty_pts", 0))
			_add_breakdown_row("Colisões (%d)" % int(g.get("collisions_in_run", 0)), ("-%d PTS" % col_pen) if col_pen > 0 else "0 PTS", RED if col_pen > 0 else MUTED)
			_add_breakdown_row("Tempo de Voo", "%.1fs" % float(g.get("elapsed_s", 0.0)), MUTED)
			_add_breakdown_row("Posição no Hall", ("#%d" % rank) if rank > 0 else "Fora do Top 10", GOLD if rank == 1 else (GREEN if rank > 0 else MUTED))
			_add_breakdown_row("PONTUAÇÃO TOTAL", "%d PTS" % sc, GOLD, 16)

		_populate_hall_list(_res_hall_list, entries, highlight_id, 6, true)
		_style_btn(_btn_retry, Color("0f3a30"), AMBER if (src_str == "RC2" and _rc_res_action == 0) else av_accent, Color.WHITE, 13, 3 if (src_str == "RC2" and _rc_res_action == 0) else 2)
		if mp_in_room:
			_btn_res_room.text = "🌐 SALA %s" % mp_code
			_style_btn(_btn_res_room, Color("1a2210"), AMBER if (src_str == "RC2" and _rc_res_action == 1) else GOLD, GOLD, 11, 2 if (src_str == "RC2" and _rc_res_action == 1) else 1)
		else:
			_btn_res_room.text = "🌐 CRIAR SALA"
			_style_btn(_btn_res_room, Color("0e3a2f"), AMBER if (src_str == "RC2" and _rc_res_action == 1) else GREEN, GREEN, 11, 2 if (src_str == "RC2" and _rc_res_action == 1) else 1)
		_style_btn(_btn_res_swap, Color("162736"), AMBER if (src_str == "RC2" and _rc_res_action == 2) else CYAN, CYAN, 11, 2 if (src_str == "RC2" and _rc_res_action == 2) else 1)
		_style_btn(_btn_res_hall, Color("1f2937"), AMBER if (src_str == "RC2" and _rc_res_action == 3) else GOLD, GOLD, 11, 2 if (src_str == "RC2" and _rc_res_action == 3) else 1)
		_style_btn(_btn_res_exit, Color("36181f"), AMBER if (src_str == "RC2" and _rc_res_action == 4) else RED, RED, 11, 2 if (src_str == "RC2" and _rc_res_action == 4) else 1)
		var res_room_lbl := ("SALA %s" % mp_code) if mp_in_room else "CRIAR SALA"
		var res_names := ["JOGAR NOVAMENTE", res_room_lbl, "LOBBY / TROCAR", "HALL COMPLETO", "SAIR GAME"]
		if src_str == "RC2":
			_res_rc_lbl.text = "RC 2 [%s] • Stick ←→ · Foto / Dial R → vai · Dial R ← lobby · 2 Dials / C2: Sala" % res_names[clampi(_rc_res_action, 0, res_names.size() - 1)]
		else:
			_res_rc_lbl.text = "Enter: Jogar novamente  •  F4: Lobby  •  F5: Hall  •  F10: Criar Sala Online"

	call_deferred("_layout")
