extends Control
## Display-only HUD: no flight commands or network requests.
const GameAvatars = preload("res://game_avatars.gd")
const INK := Color("e9f1f6")
const MUTED := Color("a4b9c8")
const CYAN := Color("59d9ef")
const GREEN := Color("70e0aa")
const AMBER := Color("ffc777")
const RED := Color("ff8181")
var data: Dictionary = {}
var details := true

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func update_display(snapshot: Dictionary) -> void:
	data = snapshot
	queue_redraw()

func _panel(rect: Rect2, accent: Color = Color("324b5c")) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.075, 0.105, 0.88)
	style.border_color = accent
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	draw_style_box(style, rect)

func _text(pos: Vector2, value: String, px: int = 15, color: Color = INK, width: float = -1.0) -> void:
	draw_string(ThemeDB.fallback_font, pos, value, HORIZONTAL_ALIGNMENT_LEFT, width, px, color)

func _metric(pos: Vector2, caption: String, value: String, unit: String) -> void:
	_text(pos, caption, 12, MUTED)
	_text(pos + Vector2(0, 31), value, 27, INK)
	_text(pos + Vector2(0, 49), unit, 12, MUTED)

func _stick(center: Vector2, value: Vector2, label: String, live: bool) -> void:
	draw_circle(center, 37, Color("172b39"))
	draw_arc(center, 37, 0, TAU, 64, Color("4b697b"), 1.5, true)
	draw_line(center - Vector2(37, 0), center + Vector2(37, 0), Color("365263"))
	draw_line(center - Vector2(0, 37), center + Vector2(0, 37), Color("365263"))
	var p := center + Vector2(value.x, -value.y).limit_length() * 31.0
	draw_line(center, p, CYAN if live else MUTED, 2.0, true)
	draw_circle(p, 6, CYAN if live else MUTED)
	_text(center + Vector2(-36, 55), label, 11, MUTED)

func _draw_dial_bar(pos: Vector2, width: float, value: float, caption: String, live: bool) -> void:
	_text(pos, caption, 10, MUTED)
	var track := Rect2(pos.x, pos.y + 5, width, 6)
	draw_rect(track, Color("172b39"), true)
	var mid := pos.x + width * 0.5
	var clamped := clampf(value if live else 0.0, -1.0, 1.0)
	var fill_w := absf(clamped) * width * 0.5
	var fill_x := mid if clamped >= 0.0 else mid - fill_w
	draw_rect(Rect2(fill_x, pos.y + 5, fill_w, 6), CYAN if live else MUTED, true)
	draw_line(Vector2(mid, pos.y + 3), Vector2(mid, pos.y + 13), Color("4b697b"), 1.0)

func _format_rec(seconds: float) -> String:
	var total := maxi(0, int(seconds))
	return "%02d:%02d" % [int(total / 60), total % 60]

func _academy_color(ac_mode: String) -> Color:
	if ac_mode == "demo":
		return AMBER
	if ac_mode == "course":
		return CYAN
	if ac_mode == "game":
		return GREEN
	return MUTED

func _draw_radar(origin: Vector2, radius: float) -> void:
	_panel(Rect2(origin.x - radius - 10.0, origin.y - radius - 10.0, radius * 2.0 + 20.0, radius * 2.0 + 28.0))
	draw_circle(origin, radius, Color("10202b"))
	draw_arc(origin, radius, 0, TAU, 48, Color("3b5769"), 1.2, true)
	draw_arc(origin, radius * 0.5, 0, TAU, 36, Color("243947"), 1.0, true)
	# Home marker in center
	_text(origin + Vector2(-4, 4), "H", 11, AMBER)
	# Next checkpoint target dot in Game mode
	var g_info: Dictionary = data.get("game", {})
	if bool(g_info.get("active", false)) and int(g_info.get("next_cp", 0)) < int(g_info.get("total_cp", 5)):
		var cp_rel: Vector2 = g_info.get("next_cp_rel", Vector2.ZERO)
		var cp_scaled := Vector2(cp_rel.x, cp_rel.y) / 100.0 * (radius - 6.0)
		if cp_scaled.length() > radius - 6.0:
			cp_scaled = cp_scaled.normalized() * (radius - 6.0)
		draw_circle(origin + cp_scaled, 4.5, AMBER)
		draw_arc(origin + cp_scaled, 7.0, 0, TAU, 16, AMBER, 1.2, true)
	# Relative drone position (scale: 120m -> radius)
	var rel: Vector2 = data.get("drone_rel", Vector2.ZERO)
	var scaled := Vector2(rel.x, rel.y) / 100.0 * (radius - 6.0)
	if scaled.length() > radius - 6.0:
		scaled = scaled.normalized() * (radius - 6.0)
	var dp := origin + scaled
	var h_rad := deg_to_rad(float(data.get("heading", 0.0)))
	var dir := Vector2(sin(h_rad), -cos(h_rad))
	draw_circle(dp, 4.5, CYAN)
	draw_line(dp, dp + dir * 11.0, CYAN, 2.0)
	# Wind indicator arrow
	var wspd := float(data.get("wind_speed_ms", 0.0))
	if wspd > 0.3:
		var wrad := deg_to_rad(float(data.get("wind_dir_deg", 0.0)))
		var wdir := Vector2(sin(wrad), -cos(wrad))
		var w0 := origin + Vector2(radius - 14.0, -radius + 14.0)
		draw_line(w0 - wdir * 7.0, w0 + wdir * 7.0, AMBER, 1.5)
	_text(Vector2(origin.x - radius - 2.0, origin.y + radius + 12.0), "RADAR HOME / VLOS", 9, MUTED)

func _draw_proximity_arcs(w: float, h: float, prox: Dictionary) -> void:
	var c := Vector2(w * 0.5, h * 0.5)
	var dirs := [
		["front", -PI * 0.75, -PI * 0.25, Vector2(0, -108)],
		["right", -PI * 0.25, PI * 0.25, Vector2(118, 4)],
		["back", PI * 0.25, PI * 0.75, Vector2(0, 122)],
		["left", PI * 0.75, PI * 1.25, Vector2(-148, 4)],
	]
	for item in dirs:
		var d := float(prox.get(item[0], 99.9))
		if d > 6.0:
			continue
		var col := RED if d < 2.5 else AMBER
		draw_arc(c, 92.0, float(item[1]), float(item[2]), 18, col, 3.5, true)
		_text(c + item[3], "%.1fm" % d, 12, col)

func _draw_game_scoreboard(w: float, g_hud: Dictionary) -> void:
	var box := Rect2(w * 0.5 - 270.0, 138.0, 540.0, 68.0)
	var av_id := str(g_hud.get("avatar_id", "falcon"))
	var av := GameAvatars.get_by_id(av_id)
	var av_col: Color = av["accent"]
	var g_fin := bool(g_hud.get("finished", false))
	_panel(box, AMBER if g_fin else av_col)

	# Left: Avatar portrait + pilot name + streak badge
	var av_center := Vector2(box.position.x + 32.0, box.position.y + 34.0)
	GameAvatars.draw_avatar(self, av_center, 20.0, av_id, true)
	_text(Vector2(box.position.x + 60.0, box.position.y + 24.0), str(g_hud.get("player_name", "PILOTO")), 12, INK, 110.0)
	var streak := int(g_hud.get("streak", 0))
	if streak >= 2:
		_text(Vector2(box.position.x + 60.0, box.position.y + 41.0), "STREAK x%d" % streak, 11, AMBER, 110.0)
	else:
		_text(Vector2(box.position.x + 60.0, box.position.y + 41.0), str(av["name"]), 10, av_col, 110.0)
	var photos_n := int(g_hud.get("photos_awarded", 0))
	_text(Vector2(box.position.x + 60.0, box.position.y + 56.0), "FOTO %d/4" % photos_n, 10, MUTED, 110.0)

	# Center: Arcade score + 5 ring progress dots + Home Pad indicator
	var sc := int(g_hud.get("score", 0))
	var cx := box.position.x + 190.0
	_text(Vector2(cx, box.position.y + 23.0), "SCORE %05d" % sc, 18, Color("fbbf24") if g_fin else GREEN, 180.0)

	var n_cp := int(g_hud.get("next_cp", 0))
	var tot_cp := int(g_hud.get("total_cp", 5))
	for i in range(tot_cp):
		var rc := Vector2(cx + 8.0 + float(i) * 24.0, box.position.y + 39.0)
		var dot_col := GREEN if i < n_cp else (AMBER if i == n_cp and not g_fin else Color("2c4557"))
		if i < n_cp:
			draw_circle(rc, 6.5, dot_col)
		else:
			draw_arc(rc, 6.5, 0.0, TAU, 16, dot_col, 2.0, true)
			if i == n_cp and not g_fin:
				draw_circle(rc, 2.8, AMBER)
	# Home Pad marker after the 5 rings
	var hc := Vector2(cx + 8.0 + float(tot_cp) * 24.0 + 4.0, box.position.y + 39.0)
	var home_ready := n_cp >= tot_cp and not g_fin
	draw_circle(hc, 7.5, Color("fbbf24") if home_ready else Color("172b39"))
	draw_arc(hc, 7.5, 0.0, TAU, 16, AMBER if home_ready else Color("3b5769"), 1.5, true)
	_text(hc + Vector2(-3.5, 3.5), "H", 9, Color("0a1720") if home_ready else MUTED)

	var cp_msg := ""
	if g_fin:
		cp_msg = "MEDALHA %s" % str(g_hud.get("medal", "CONCLUÍDO"))
	elif n_cp >= tot_cp:
		cp_msg = "POUSE NO HOME PAD! (%.0fm)" % float(g_hud.get("next_cp_dist", 0.0))
	else:
		cp_msg = "ANEL %d/%d  •  %.0fm" % [n_cp + 1, tot_cp, float(g_hud.get("next_cp_dist", 0.0))]
	_text(Vector2(cx, box.position.y + 59.0), cp_msg, 11, AMBER if home_ready else INK, 200.0)

	# Right: Countdown timer + Best record comparison
	var t_left := float(g_hud.get("time_left_s", 120.0))
	var t_col := RED if t_left <= 15.0 else (AMBER if t_left <= 30.0 else INK)
	var rx := box.position.x + 408.0
	_text(Vector2(rx, box.position.y + 30.0), _format_rec(t_left), 24, t_col, 120.0)
	var best_sc := int(g_hud.get("best_score", 0))
	if sc > best_sc and sc > 0:
		_text(Vector2(rx, box.position.y + 52.0), "★ RECORDE!", 11, Color("fbbf24"), 120.0)
	else:
		_text(Vector2(rx, box.position.y + 52.0), "REC %d" % best_sc, 11, MUTED, 120.0)

func _draw_game_waypoint(w: float, h: float, g_hud: Dictionary) -> void:
	if bool(g_hud.get("finished", false)) or not g_hud.has("target_screen_pos"):
		return
	var spos: Vector2 = g_hud.get("target_screen_pos", Vector2.ZERO)
	var in_front := bool(g_hud.get("target_in_front", false))
	var label := str(g_hud.get("target_label", ""))
	var is_home := int(g_hud.get("next_cp", 0)) >= int(g_hud.get("total_cp", 5))
	var col := Color("fbbf24") if is_home else CYAN
	var pad := 44.0
	var inside := in_front and spos.x >= pad and spos.x <= w - pad and spos.y >= 115.0 and spos.y <= h - 120.0
	if inside:
		var r := 12.0
		var pts := PackedVector2Array([
			spos + Vector2(0.0, -r),
			spos + Vector2(r, 0.0),
			spos + Vector2(0.0, r),
			spos + Vector2(-r, 0.0),
			spos + Vector2(0.0, -r),
		])
		draw_polyline(pts, col, 2.0, true)
		draw_circle(spos, 2.5, col)
		_text(spos + Vector2(15.0, 4.0), label, 11, col)
	else:
		var center := Vector2(w * 0.5, h * 0.5)
		var dir := (spos - center)
		if not in_front:
			dir = -dir
		if dir.length_squared() < 0.001:
			dir = Vector2(0.0, -1.0)
		dir = dir.normalized()
		var edge := Vector2(
			clampf(center.x + dir.x * (w * 0.45), pad, w - pad),
			clampf(center.y + dir.y * (h * 0.40), 115.0, h - 125.0)
		)
		var perp := Vector2(-dir.y, dir.x)
		var arrow := PackedVector2Array([
			edge + dir * 12.0,
			edge - dir * 6.0 + perp * 7.0,
			edge - dir * 6.0 - perp * 7.0,
		])
		draw_colored_polygon(arrow, col)
		_text(edge + Vector2(-36.0, 20.0), label, 10, col)

func _draw_game_popups(w: float, g_hud: Dictionary) -> void:
	var popups: Array = g_hud.get("popups", [])
	for i in range(popups.size()):
		var item: Variant = popups[i]
		if not item is Dictionary:
			continue
		var age := float(item.get("age", 0.0))
		var alpha := clampf(1.0 - (age / 1.8), 0.0, 1.0)
		var col: Color = item.get("color", GREEN)
		col.a = alpha
		var txt := str(item.get("text", ""))
		var y := 232.0 - age * 26.0 - float(popups.size() - 1 - i) * 18.0
		_text(Vector2(w * 0.5 - 120.0, y), txt, 14, col, 240.0)

func _draw() -> void:
	if data.is_empty():
		return
	var w := size.x
	var h := size.y
	if w < 800 or h < 450:
		return
	var live: bool = data.get("fresh", false)
	var valid: bool = data.get("valid", false)
	var armed: bool = data.get("armed", false)
	var airborne: bool = data.get("airborne", false)
	var recording: bool = data.get("recording", false)
	var rth_active: bool = data.get("rth_active", false)
	var flight_pause: bool = data.get("flight_pause", false)
	var focus_locked: bool = data.get("focus_locked", false)
	var zoom_factor: float = float(data.get("zoom_factor", 1.0))
	var gimbal_deg: float = float(data.get("gimbal_deg", -7.0))
	var photo_flash: float = float(data.get("photo_flash", 0.0))
	var bat_pct: float = float(data.get("battery_pct", 100.0))
	var gnss_on: bool = bool(data.get("gnss_enabled", true))
	var sig_pct: float = float(data.get("signal_pct", 100.0))
	var apas_on: bool = bool(data.get("apas_enabled", true))
	var mode_str := str(data.get("mode", "NORMAL"))

	if photo_flash > 0.01:
		draw_rect(Rect2(0, 0, w, h), Color(1.0, 1.0, 1.0, photo_flash * 0.25), true)

	var link_color := GREEN if live else (AMBER if valid else RED)
	var link := "RC 2 LIVE" if live else ("RC 2 STALE" if valid else "RC 2 INDISPONÍVEL")
	var ac_online := bool(data.get("academy_online", false))
	var ac_mode := str(data.get("academy_mode", ""))
	var ac_label := str(data.get("academy_mode_label", "LOCAL"))
	var scen_str := str(data.get("scenario", "LIVRE"))
	_panel(Rect2(16, 16, w - 32, 66))
	_text(Vector2(32, 42), "SIS / SIMULATOR", 21)
	if ac_online:
		var ac_col := _academy_color(ac_mode)
		_text(Vector2(32, 64), "FLIGHT LAB  •  %s  •  ACADEMY: %s" % [scen_str, ac_label], 11, ac_col, 210)
	else:
		_text(Vector2(32, 64), "FLIGHT LAB  •  %s" % scen_str, 11, CYAN)
	_text(Vector2(248, 42), str(data.get("scene", "")), 14, INK, maxf(80, w - 880))
	_text(Vector2(248, 64), "%s  •  ZOOM %.1fx  •  SD %.1fGB" % [str(data.get("camera", "")), zoom_factor, float(data.get("sd_free_gb", 64.0))], 11, MUTED)

	# Systems strip (Battery, GNSS, Signal O4, Wind, APAS)
	var bat_col := RED if bat_pct <= 15.0 else (AMBER if bat_pct <= 28.0 else GREEN)
	var sx := w - 670.0
	_text(Vector2(sx, 42), "BAT %3.0f%% (%.1fV)" % [bat_pct, float(data.get("voltage", 16.8))], 13, bat_col)
	var gnss_txt := "GNSS %d" % int(data.get("satellites", 18)) if gnss_on else "ATTI (SEM GNSS)"
	_text(Vector2(sx + 132.0, 42), gnss_txt, 12, GREEN if gnss_on else AMBER)
	_text(Vector2(sx, 64), "O4 %3.0f%%  •  VENTO %.1f m/s" % [sig_pct, float(data.get("wind_speed_ms", 0.0))], 11, RED if sig_pct <= 5.0 else MUTED)
	var apas_txt := "APAS OFF (SPORT)" if mode_str == "SPORT" else ("APAS ON" if apas_on else "APAS OFF")
	_text(Vector2(sx + 165.0, 64), apas_txt, 11, AMBER if (not apas_on or mode_str == "SPORT") else GREEN)

	if recording:
		draw_circle(Vector2(w - 454, 37), 5, RED)
		_text(Vector2(w - 444, 42), "REC " + _format_rec(float(data.get("record_elapsed", 0.0))), 12, RED)
	elif rth_active:
		_text(Vector2(w - 454, 42), "RTH (" + str(data.get("rth_phase", "")) + ")", 12, AMBER)
	elif flight_pause:
		_text(Vector2(w - 454, 42), "PAUSE", 12, AMBER)
	elif focus_locked:
		_text(Vector2(w - 454, 42), "AF LOCK", 12, GREEN)

	_text(Vector2(w - 360, 43), str(data.get("source", "")) + " / " + mode_str, 15)
	_text(Vector2(w - 360, 64), "GIMB %.0f° • FOTOS %d • CLIPS %d" % [gimbal_deg, int(data.get("photo_count", 0)), int(data.get("clips_count", 0))], 11, MUTED)
	draw_circle(Vector2(w - 196, 37), 5, link_color)
	_text(Vector2(w - 184, 42), link, 13, link_color)
	_text(Vector2(w - 184, 64), "ARMADO" if armed else ("HOLD" if airborne else "DESARMADO"), 12, GREEN if armed else AMBER)

	# Flight telemetry card
	_panel(Rect2(16, 96, 276, 167))
	_metric(Vector2(32, 120), "ALTITUDE LOCAL", "%.1f" % float(data.get("alt", 0)), "m  /  referência local")
	_metric(Vector2(162, 120), "VELOCIDADE", "%.1f" % float(data.get("speed", 0)), "m/s")
	draw_line(Vector2(32, 178), Vector2(274, 178), Color("324b5c"))
	_metric(Vector2(32, 198), "DISTÂNCIA HOME", "%.1f" % float(data.get("distance", 0)), "m")
	_metric(Vector2(162, 198), "RUMO LOCAL", "%03d°" % int(data.get("heading", 0)), "0 = -Z")

	# Mission goal strip under telemetry card
	var goal := str(data.get("mission_goal", ""))
	if ac_online:
		var card_col := _academy_color(ac_mode)
		var header_meta := "ACADEMY · MODO %s" % ac_label
		var ac_course := str(data.get("academy_course", ""))
		var ac_student := str(data.get("academy_student", ""))
		if not ac_course.is_empty():
			header_meta += " • " + ac_course
		if not ac_student.is_empty():
			header_meta += " (" + ac_student + ")"
		_panel(Rect2(16, 268, 340, 66), card_col)
		_text(Vector2(26, 285), header_meta, 11, card_col, 320)
		_text(Vector2(26, 303), str(data.get("academy_mission_title", "")), 12, INK, 320)
		_text(Vector2(26, 321), goal, 11, CYAN, 320)
	elif not goal.is_empty():
		_panel(Rect2(16, 270, 310, 36))
		_text(Vector2(26, 293), goal, 11, CYAN, 290)

	var center := Vector2(w / 2, 112)
	var heading: float = data.get("heading", 0.0)
	_panel(Rect2(center.x - 142, 94, 284, 40))
	for i in range(-2, 3):
		var x := center.x + i * 55.0
		var angle := int(posmod(int(heading / 15.0) * 15 + i * 15, 360))
		_text(Vector2(x - 13, 120), "%03d" % angle, 12, MUTED)
	draw_line(center + Vector2(0, -15), center + Vector2(0, -5), CYAN, 2)

	if str(data.get("camera", "")) == "FPV":
		var cross := Vector2(w / 2, h / 2)
		draw_line(cross - Vector2(24, 0), cross - Vector2(5, 0), INK, 1.5)
		draw_line(cross + Vector2(5, 0), cross + Vector2(24, 0), INK, 1.5)
		draw_line(cross - Vector2(0, 12), cross + Vector2(0, 12), INK, 1.0)

	# Proximity sensor arcs
	var prox_dict: Dictionary = data.get("prox", {})
	if not prox_dict.is_empty():
		_draw_proximity_arcs(w, h, prox_dict)

	# Gimbal pitch vertical scale
	var g_x := 36.0
	var g_top := maxf(h * 0.48, 366.0) if ac_online else h * 0.48
	var g_height := 118.0
	_panel(Rect2(16, g_top - 22, 68, g_height + 42))
	_text(Vector2(24, g_top - 4), "GIMB", 10, CYAN)
	draw_line(Vector2(g_x, g_top + 6), Vector2(g_x, g_top + g_height), Color("4b697b"), 2.0)
	var g_ratio := clampf((30.0 - gimbal_deg) / 120.0, 0.0, 1.0)
	var g_y := g_top + 6.0 + g_ratio * (g_height - 6.0)
	draw_circle(Vector2(g_x, g_y), 5.0, CYAN)
	_text(Vector2(g_x + 10, g_y + 4), "%+.0f°" % gimbal_deg, 11, INK)

	# Bottom-left Attitude / Home Radar
	_draw_radar(Vector2(76.0, h - 134.0), 46.0)

	# Operational Alerts / Warnings
	var warn_msg := ""
	var warn_col := AMBER
	var smart_cd := float(data.get("smart_rth_countdown", -1.0))
	if bool(data.get("critical_autoland", false)):
		warn_msg = "BATERIA CRÍTICA <= 10% • POUSO AUTOMÁTICO EM CURSO (MOVA STICKS PARA DESVIAR)"
		warn_col = RED
	elif sig_pct <= 0.5:
		warn_msg = "PERDA DE SINAL O4 • FAILSAFE EXECUTANDO"
		warn_col = RED
	elif smart_cd > 0.0:
		warn_msg = "SMART RTH EM %.0fs • BATERIA BAIXA (PRESSIONE H OU P PARA CANCELAR)" % ceilf(smart_cd)
		warn_col = AMBER
	elif bool(data.get("rth_low_warning", false)):
		warn_msg = "ATENÇÃO RTH: ALTITUDE RTH (%.0fm) MENOR QUE OBSTÁCULO (%.0fm)" % [float(data.get("rth_altitude_m", 20.0)), float(data.get("rth_obstacle_h", 14.0))]
		warn_col = RED
	elif bool(data.get("apas_braking", false)):
		warn_msg = "APAS ATIVO • FREIO ANTI-COLISÃO (%s)" % str(prox_dict.get("nearest_name", "OBSTÁCULO"))
		warn_col = AMBER
	elif bool(data.get("high_wind_warning", false)):
		warn_msg = "ALERTA DE VENTO FORTE (%.1f m/s) • RESERVA RTH %.0f%%" % [float(data.get("wind_speed_ms", 0.0)), float(data.get("rth_reserve_pct", 18.0))]
		warn_col = AMBER

	var g_hud: Dictionary = data.get("game", {})
	var game_active := bool(g_hud.get("active", false))
	var game_modal_open := bool(data.get("game_modal_open", false))
	var show_game_hud := game_active and not game_modal_open
	if show_game_hud:
		_draw_game_waypoint(w, h, g_hud)
		_draw_game_scoreboard(w, g_hud)
		_draw_game_popups(w, g_hud)
		if str(g_hud.get("phase", "")) == "PLAYING" and not bool(g_hud.get("started", false)) and not bool(g_hud.get("finished", false)):
			var prompt := "PRONTO, %s! ARME (ESPAÇO / CSC) E DECOLE PARA INICIAR" % str(g_hud.get("player_name", "PILOTO"))
			_panel(Rect2(w / 2 - 255, h - 144, 510, 30), CYAN)
			_text(Vector2(w / 2 - 240, h - 124), prompt, 12, CYAN, 480)

	var alert_y := 214.0 if show_game_hud else 144.0
	if not warn_msg.is_empty():
		_panel(Rect2(w / 2 - 280, alert_y, 560, 30), warn_col)
		_text(Vector2(w / 2 - 266, alert_y + 20.0), warn_msg, 12, warn_col, 532)

	var toast_y := 250.0 if show_game_hud else 180.0
	var toast := str(data.get("toast", ""))
	if not toast.is_empty():
		_panel(Rect2(w / 2 - 195, toast_y, 390, 30), CYAN)
		_text(Vector2(w / 2 - 180, toast_y + 20.0), toast, 12, CYAN, 360)

	var cp_msg := str(data.get("copilot_callout", ""))
	if not cp_msg.is_empty():
		var cp_y := 286.0 if show_game_hud else 216.0
		_panel(Rect2(w / 2 - 260, cp_y, 520, 32), CYAN)
		_text(Vector2(w / 2 - 246, cp_y + 21.0), "CO-PILOT: " + cp_msg, 12, CYAN, 492)

	var message := "CONTROLE ATIVO" if armed else ("HOLD • centralize e rearme" if airborne else "ESPAÇO ou CSC • armar com sticks neutros")
	if rth_active:
		message = "RTH (%s) • mova os sticks ou pressione H/P para retomar controle" % str(data.get("rth_phase", ""))
	elif flight_pause:
		message = "FLIGHT PAUSE • freio ativo (P ou mova sticks para retomar)"
	elif str(data.get("source", "")) == "RC2" and not live:
		message = "RC 2 sem amostra válida • verifique a bridge e o modo full"
	elif not str(data.get("debrief", "")).is_empty() and not airborne:
		message = str(data.get("debrief", ""))
	_panel(Rect2(w / 2 - 270, h - 104, 540, 36))
	_text(Vector2(w / 2 - 254, h - 81), message, 13, GREEN if armed and not rth_active and not flight_pause else AMBER, 508)

	if details:
		var trig_mode := str(data.get("dial_trigger_mode", "off"))
		var box_h := 338.0 if trig_mode != "off" else 304.0
		_panel(Rect2(w - 260, 96, 244, box_h))
		_text(Vector2(w - 244, 120), "ENTRADA RC 2  /  " + str(data.get("stick_mode", "mode2")).to_upper(), 12, CYAN)
		var a: Vector4 = data.get("raw_axes", Vector4.ZERO) if live else Vector4.ZERO
		_stick(Vector2(w - 193, 174), Vector2(a.w, a.z), "YAW / VERT", live)
		_stick(Vector2(w - 85, 174), Vector2(a.x, a.y), "ROLL / PITCH", live)
		var dials: Vector2 = data.get("dials", Vector2.ZERO)
		_draw_dial_bar(Vector2(w - 244, 248), 96, dials.x, "DIAL L (GIMB)", live)
		_draw_dial_bar(Vector2(w - 128, 248), 96, dials.y, "DIAL R (ZOOM)", live)
		var csc_prog := float(data.get("csc_progress", 0.0))
		if csc_prog > 0.0:
			_text(Vector2(w - 244, 278), "CSC ARMAR/DESARMAR: %d%%" % int(csc_prog * 100), 11, AMBER)
		_text(Vector2(w - 244, 298), "C1: %s" % str(data.get("c1_action", "")), 11, MUTED, 212)
		_text(Vector2(w - 244, 314), "C2: %s" % str(data.get("c2_action", "")), 11, MUTED, 212)
		_text(Vector2(w - 244, 338), "Pacote: %s" % str(data.get("packet", -1)), 12, MUTED)
		_text(Vector2(w - 244, 358), "Idade local: %s" % str(data.get("age", "—")), 12, MUTED)
		_text(Vector2(w - 244, 378), "FPS: %s" % str(data.get("fps", 0)), 11, MUTED)
		if trig_mode != "off":
			var prefix := "FLICK" if trig_mode == "flick" else "BTN"
			_text(Vector2(w - 244, 402), "%s R+: Foto • R-: REC" % prefix, 11, CYAN, 212)
			_text(Vector2(w - 244, 418), "%s L-: Home • L+: Pause" % prefix, 11, CYAN, 212)

	_panel(Rect2(16, h - 56, w - 32, 40))
	_text(
		Vector2(28, h - 31),
		"1 RC2  2 Tecl  Esp/CSC Armar  H Home  U SetHome  P Pause  K Foto  V Film  N Desaf  B Vento  T GNSS  O APAS  L Som  R Reset  F4 Game  F5 Hall  F1 Diag",
		11,
		INK,
		w - 56
	)
