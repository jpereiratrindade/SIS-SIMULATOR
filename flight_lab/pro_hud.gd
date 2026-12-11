extends Control
## Clean DJI RC 2 / DJI Fly HUD with multi-world tactical minimap and optional F1 diagnostics.
const GameAvatars = preload("res://game_avatars.gd")

const INK := Color("e9f1f6")
const MUTED := Color("9ab0c0")
const CYAN := Color("59d9ef")
const GREEN := Color("70e0aa")
const AMBER := Color("ffc777")
const RED := Color("ff8181")

var data: Dictionary = {}
var details := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func update_display(snapshot: Dictionary) -> void:
	data = snapshot
	queue_redraw()

func _panel(rect: Rect2, accent: Color = Color("2b4354"), alpha: float = 0.84) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.032, 0.068, 0.098, alpha)
	style.border_color = accent
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	draw_style_box(style, rect)

func _text(pos: Vector2, value: String, px: int = 14, color: Color = INK, width: float = -1.0) -> void:
	draw_string(ThemeDB.fallback_font, pos, value, HORIZONTAL_ALIGNMENT_LEFT, width, px, color)

func _stick(center: Vector2, value: Vector2, label: String, live: bool) -> void:
	draw_circle(center, 35, Color("172b39"))
	draw_arc(center, 35, 0, TAU, 48, Color("4b697b"), 1.5, true)
	draw_line(center - Vector2(35, 0), center + Vector2(35, 0), Color("365263"))
	draw_line(center - Vector2(0, 35), center + Vector2(0, 35), Color("365263"))
	var p := center + Vector2(value.x, -value.y).limit_length() * 29.0
	draw_line(center, p, CYAN if live else MUTED, 2.0, true)
	draw_circle(p, 5.5, CYAN if live else MUTED)
	_text(center + Vector2(-34, 51), label, 10, MUTED)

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

func _clamp_to_rect(p: Vector2, inner: Rect2) -> Vector2:
	return Vector2(
		clampf(p.x, inner.position.x, inner.position.x + inner.size.x),
		clampf(p.y, inner.position.y, inner.position.y + inner.size.y)
	)

func _draw_minimap(rect: Rect2) -> void:
	_panel(rect, Color("355469"), 0.88)
	var inner := rect.grow(-5.0)
	draw_rect(inner, Color("0a1721"), true)

	var c := inner.get_center()
	var half := minf(inner.size.x, inner.size.y) * 0.5
	const WORLD_RANGE := 55.0
	var scale := half / WORLD_RANGE
	var world_id := str(data.get("world_id", "LEGACY"))
	var drone_xz: Vector2 = data.get("drone_pos_xz", Vector2.ZERO)
	var home_xz: Vector2 = data.get("home_pos_xz", Vector2.ZERO)

	# Concentric range rings (25m and 50m)
	draw_arc(c, 25.0 * scale, 0.0, TAU, 36, Color("183040"), 1.0, true)
	draw_arc(c, 50.0 * scale, 0.0, TAU, 48, Color("203c4f"), 1.0, true)
	draw_line(Vector2(inner.position.x, c.y), Vector2(inner.position.x + inner.size.x, c.y), Color("142633"), 1.0)
	draw_line(Vector2(c.x, inner.position.y), Vector2(c.x, inner.position.y + inner.size.y), Color("142633"), 1.0)

	var to_map := func(wx: float, wz: float) -> Vector2:
		return c + Vector2(wx - drone_xz.x, wz - drone_xz.y) * scale

	# World-specific ground overlays
	if world_id == "LEGACY":
		var trail_pts := PackedVector2Array()
		for step_i in range(-7, 8):
			var tz := drone_xz.y + float(step_i) * 8.0
			var tx := 14.0 + sin(tz * 0.045) * 3.0
			var mp: Vector2 = to_map.call(tx, tz)
			if inner.has_point(mp):
				trail_pts.append(mp)
		if trail_pts.size() >= 2:
			draw_polyline(trail_pts, Color(0.45, 0.36, 0.24, 0.55), 3.0, true)
	elif world_id == "ARENA":
		var a0: Vector2 = _clamp_to_rect(to_map.call(-50.0, -50.0), inner)
		var a1: Vector2 = _clamp_to_rect(to_map.call(50.0, 50.0), inner)
		draw_rect(Rect2(a0, a1 - a0), Color("29485e"), false, 1.2)

	# Non-landable zones (e.g. PAMPA pond)
	for nlz in data.get("world_no_land_zones", []):
		if not nlz is Dictionary:
			continue
		var zc: Vector3 = nlz.get("center", Vector3.ZERO)
		var zp: Vector2 = to_map.call(zc.x, zc.z)
		if zp.distance_to(c) <= half + 12.0:
			var zr := clampf(float(nlz.get("radius", 8.0)) * scale, 4.0, 26.0)
			if inner.has_point(zp):
				draw_circle(zp, zr, Color(0.14, 0.42, 0.68, 0.70))
				draw_arc(zp, zr, 0.0, TAU, 20, CYAN, 1.0, true)

	# Experimental agricultural plots (FARM)
	for pl in data.get("world_plots", []):
		if not pl is Dictionary:
			continue
		var pc: Vector3 = pl.get("center", Vector3.ZERO)
		var ps: Vector2 = pl.get("size", Vector2(18.0, 14.0))
		var p0: Vector2 = to_map.call(pc.x - ps.x * 0.5, pc.z - ps.y * 0.5)
		var p1: Vector2 = to_map.call(pc.x + ps.x * 0.5, pc.z + ps.y * 0.5)
		if inner.has_point(p0) or inner.has_point(p1):
			var cp0 := _clamp_to_rect(p0, inner)
			var cp1 := _clamp_to_rect(p1, inner)
			var prect := Rect2(cp0, cp1 - cp0)
			if prect.size.x >= 2.0 and prect.size.y >= 2.0:
				draw_rect(prect, Color(0.18, 0.45, 0.25, 0.50), true)
				draw_rect(prect, Color(0.44, 0.88, 0.66, 0.70), false, 1.0)

	# Obstacles (trees, towers, buildings, fences, cables, poles)
	var obs_list: Array = data.get("obstacles", [])
	for item in obs_list:
		if not item is Dictionary:
			continue
		var kind := str(item.get("kind", ""))
		var o_type := str(item.get("type", "cylinder"))
		var oc: Vector3 = item.get("center", Vector3.ZERO)
		if kind == "fence" or (kind.is_empty() and o_type == "box"):
			var he: Vector3 = item.get("half_extents", Vector3(1.0, 1.0, 1.0))
			var p0: Vector2 = to_map.call(oc.x - he.x, oc.z - he.z)
			var p1: Vector2 = to_map.call(oc.x + he.x, oc.z + he.z)
			if inner.has_point(p0) or inner.has_point(p1):
				draw_line(_clamp_to_rect(p0, inner), _clamp_to_rect(p1, inner), Color("7a654a"), 1.8)
		elif kind == "building":
			var he_b: Vector3 = item.get("half_extents", Vector3(4.0, 2.0, 4.0))
			var b0: Vector2 = to_map.call(oc.x - he_b.x, oc.z - he_b.z)
			var b1: Vector2 = to_map.call(oc.x + he_b.x, oc.z + he_b.z)
			if inner.has_point(b0) or inner.has_point(b1):
				var cb0 := _clamp_to_rect(b0, inner)
				var cb1 := _clamp_to_rect(b1, inner)
				draw_rect(Rect2(cb0, cb1 - cb0), Color(0.45, 0.36, 0.30, 0.85), true)
		elif kind == "cable":
			var he_c: Vector3 = item.get("half_extents", Vector3(0.5, 0.5, 24.0))
			var c0: Vector2 = to_map.call(oc.x, oc.z - he_c.z)
			var c1: Vector2 = to_map.call(oc.x, oc.z + he_c.z)
			if inner.has_point(c0) or inner.has_point(c1):
				draw_line(_clamp_to_rect(c0, inner), _clamp_to_rect(c1, inner), Color("94a3b8"), 1.5)
		elif kind == "tree":
			var tp: Vector2 = to_map.call(oc.x, oc.z)
			if tp.distance_to(c) <= half - 4.0:
				var tr := maxf(3.2, float(item.get("canopy_radius", 2.3)) * scale)
				draw_circle(tp, tr, Color(0.24, 0.45, 0.22, 0.85))
				draw_arc(tp, tr, 0.0, TAU, 16, Color("65a34e"), 1.0, true)
		elif kind == "tower":
			var tw: Vector2 = to_map.call(oc.x, oc.z)
			if inner.has_point(tw):
				draw_circle(tw, 4.5, Color("ef4444"))
				draw_arc(tw, 6.0, 0.0, TAU, 16, INK, 1.0, true)
		elif kind == "pole":
			var pl_p: Vector2 = to_map.call(oc.x, oc.z)
			if inner.has_point(pl_p):
				draw_circle(pl_p, 2.5, AMBER)
		else:
			var gp: Vector2 = to_map.call(oc.x, oc.z)
			if inner.has_point(gp):
				draw_circle(gp, 2.5, MUTED)

	# World targets (bovine herd in PAMPA)
	for tgt in data.get("world_targets", []):
		if not tgt is Dictionary:
			continue
		if str(tgt.get("type", "")) != "bovine":
			continue
		var tv: Vector3 = tgt.get("pos", Vector3.ZERO)
		var tp2: Vector2 = to_map.call(tv.x, tv.z)
		if inner.has_point(tp2):
			draw_circle(tp2, 2.0, Color("f59e0b") if bool(tgt.get("primary", false)) else Color("d6b48a"))

	# Game Mode checkpoints & route
	var g_info: Dictionary = data.get("game", {})
	if bool(g_info.get("active", false)):
		var cps: Array = data.get("game_checkpoints", [])
		var next_cp := int(g_info.get("next_cp", 0))
		var prev_pt := c
		for i in range(cps.size()):
			var cp_item: Variant = cps[i]
			if not cp_item is Dictionary:
				continue
			var cp_v: Vector3 = cp_item.get("pos", Vector3.ZERO)
			var cp_p: Vector2 = to_map.call(cp_v.x, cp_v.z)
			var cp_clamped := _clamp_to_rect(cp_p, inner.grow(-6.0))
			if i >= next_cp:
				draw_line(prev_pt, cp_clamped, Color(1.0, 0.78, 0.46, 0.40), 1.2)
				prev_pt = cp_clamped
			var col := GREEN if i < next_cp else (AMBER if i == next_cp else CYAN)
			draw_circle(cp_clamped, 4.0 if i == next_cp else 3.0, col)
			if i == next_cp:
				draw_arc(cp_clamped, 6.5, 0.0, TAU, 16, AMBER, 1.3, true)

	# Flight breadcrumb trail (local player)
	var ftrail: Array = data.get("flight_trail", [])
	if ftrail.size() >= 2:
		var mapped_trail := PackedVector2Array()
		for pt in ftrail:
			if pt is Vector2:
				var mp2: Vector2 = to_map.call(pt.x, pt.y)
				if inner.has_point(mp2):
					mapped_trail.append(mp2)
		if mapped_trail.size() >= 2:
			draw_polyline(mapped_trail, Color(0.35, 0.85, 0.94, 0.72), 1.6, true)

	# Remote multiplayer peers: separate colored flight trails and drone markers
	for peer_item in data.get("remote_peers", []):
		if not peer_item is Dictionary:
			continue
		var p_col := Color.from_string(str(peer_item.get("color", "#22c55e")), Color("22c55e"))
		var p_trail: Array = peer_item.get("trail", [])
		if p_trail.size() >= 2:
			var pmapped := PackedVector2Array()
			for pt_raw in p_trail:
				if pt_raw is Array and pt_raw.size() >= 2:
					var mp_peer: Vector2 = to_map.call(float(pt_raw[0]), float(pt_raw[1]))
					if inner.has_point(mp_peer):
						pmapped.append(mp_peer)
			if pmapped.size() >= 2:
				draw_polyline(pmapped, Color(p_col.r, p_col.g, p_col.b, 0.78), 1.6, true)
		var pp: Vector2 = _clamp_to_rect(to_map.call(float(peer_item.get("pos_x", 0.0)), float(peer_item.get("pos_z", 0.0))), inner.grow(-6.0))
		var p_hrad := deg_to_rad(float(peer_item.get("heading_deg", 0.0)))
		var pfwd := Vector2(sin(p_hrad), -cos(p_hrad))
		var prgt := Vector2(pfwd.y, -pfwd.x)
		var pchev := PackedVector2Array([
			pp + pfwd * 7.0,
			pp - pfwd * 4.5 + prgt * 4.5,
			pp - pfwd * 2.0,
			pp - pfwd * 4.5 - prgt * 4.5,
		])
		draw_colored_polygon(pchev, p_col)
		_text(pp + Vector2(8.0, 3.0), str(peer_item.get("player_name", "P2")).substr(0, 10), 9, p_col)

	# Home Pad marker (clamped to minimap border if far away)
	var hp: Vector2 = _clamp_to_rect(to_map.call(home_xz.x, home_xz.y), inner.grow(-8.0))
	draw_rect(Rect2(hp - Vector2(5.5, 5.5), Vector2(11.0, 11.0)), Color("1a2c38"), true)
	draw_rect(Rect2(hp - Vector2(5.5, 5.5), Vector2(11.0, 11.0)), AMBER, false, 1.2)
	_text(hp + Vector2(-3.2, 3.5), "H", 9, AMBER)

	# Drone heading cone + directional chevron at center
	var h_rad := deg_to_rad(float(data.get("heading", 0.0)))
	var fwd := Vector2(sin(h_rad), -cos(h_rad))
	var rgt := Vector2(fwd.y, -fwd.x)
	var fov_l := (fwd.rotated(-0.52)) * 24.0
	var fov_r := (fwd.rotated(0.52)) * 24.0
	draw_colored_polygon(PackedVector2Array([c, c + fov_l, c + fov_r]), Color(0.35, 0.85, 0.94, 0.16))
	var chev := PackedVector2Array([
		c + fwd * 8.0,
		c - fwd * 5.0 + rgt * 5.5,
		c - fwd * 2.0,
		c - fwd * 5.0 - rgt * 5.5,
	])
	draw_colored_polygon(chev, CYAN)

	# Wind compass arrow in top-right corner of minimap
	var wspd := float(data.get("wind_speed_ms", 0.0))
	var gust_on := bool(data.get("gust_active", false))
	var wc := inner.position + Vector2(inner.size.x - 18.0, 16.0)
	draw_circle(wc, 11.0, Color(0.05, 0.10, 0.14, 0.85))
	if wspd > 0.3:
		var wrad := deg_to_rad(float(data.get("wind_dir_deg", 0.0)))
		var wdir := Vector2(sin(wrad), -cos(wrad))
		var wcol := AMBER if gust_on or wspd >= 8.0 else CYAN
		draw_line(wc - wdir * 7.0, wc + wdir * 7.0, wcol, 1.8)
		draw_circle(wc + wdir * 7.0, 2.0, wcol)
	_text(inner.position + Vector2(inner.size.x - 36.0, 36.0), "%.0fm/s" % wspd, 9, AMBER if gust_on else MUTED)
	_text(inner.position + Vector2(6.0, 12.0), "N • %s" % world_id, 9, MUTED)
	_text(inner.position + Vector2(5.0, inner.size.y - 5.0), "MINIMAPA", 9, MUTED)

func _draw_proximity_arcs(w: float, h: float, prox: Dictionary) -> void:
	var c := Vector2(w * 0.5, h * 0.5)
	var dirs := [
		["front", -PI * 0.75, -PI * 0.25, Vector2(0, -108)],
		["right", -PI * 0.25, PI * 0.25, Vector2(118, 4)],
		["back", PI * 0.25, PI * 0.75, Vector2(0, 122)],
		["left", PI * 0.75, 1.25 * PI, Vector2(-148, 4)],
	]
	for item in dirs:
		var d := float(prox.get(item[0], 99.9))
		if d > 6.0:
			continue
		var col := RED if d < 2.5 else AMBER
		draw_arc(c, 92.0, float(item[1]), float(item[2]), 18, col, 3.5, true)
		_text(c + item[3], "%.1fm" % d, 12, col)

func _draw_game_scoreboard(w: float, g_hud: Dictionary, m_hud: Dictionary, mission_active: bool) -> void:
	var box := Rect2(w * 0.5 - 220.0, 54.0, 440.0, 52.0)
	var av_id := str(g_hud.get("avatar_id", "falcon"))
	var av := GameAvatars.get_by_id(av_id)
	var av_col: Color = av["accent"]
	var fin := bool(m_hud.get("finished", false)) if mission_active else bool(g_hud.get("finished", false))
	_panel(box, AMBER if fin else av_col, 0.88)

	var av_center := Vector2(box.position.x + 26.0, box.position.y + 26.0)
	GameAvatars.draw_avatar(self, av_center, 17.0, av_id, true)
	_text(Vector2(box.position.x + 50.0, box.position.y + 20.0), str(g_hud.get("player_name", "PILOTO")), 11, INK, 92.0)
	var streak := int(g_hud.get("streak", 0))
	if not mission_active and streak >= 2:
		_text(Vector2(box.position.x + 50.0, box.position.y + 35.0), "STREAK x%d" % streak, 10, AMBER, 92.0)
	else:
		_text(Vector2(box.position.x + 50.0, box.position.y + 35.0), str(av["name"]), 10, av_col, 92.0)

	if mission_active:
		_text(Vector2(box.position.x + 50.0, box.position.y + 47.0), str(data.get("world_id", "PAMPA")), 9, MUTED, 92.0)
		var m_sc := int(m_hud.get("score", 0))
		var cx_m := box.position.x + 150.0
		_text(Vector2(cx_m, box.position.y + 20.0), "SCORE %05d" % m_sc, 15, Color("fbbf24") if fin else GREEN, 155.0)
		var done_n := int(m_hud.get("done_count", 0))
		var tot_n := int(m_hud.get("total_count", 3))
		var all_done := bool(m_hud.get("all_targets_done", false))
		var m_msg := "MEDALHA %s" % str(m_hud.get("medal", "CONCLUÍDO")) if fin else ("POUSE NO HOME PAD!" if all_done else "ALVOS %d/%d • FOTO (K)" % [done_n, tot_n])
		_text(Vector2(cx_m, box.position.y + 42.0), m_msg, 11, AMBER if all_done else CYAN, 170.0)
		var t_m := float(m_hud.get("time_left_s", 180.0))
		var tm_col := RED if t_m <= 15.0 else (AMBER if t_m <= 30.0 else INK)
		_text(Vector2(box.position.x + 332.0, box.position.y + 26.0), _format_rec(t_m), 20, tm_col, 98.0)
		_text(Vector2(box.position.x + 332.0, box.position.y + 43.0), "REC %d" % int(g_hud.get("best_score", 0)), 10, MUTED, 98.0)
		return

	_text(Vector2(box.position.x + 50.0, box.position.y + 47.0), "FOTO %d/4" % int(g_hud.get("photos_awarded", 0)), 9, MUTED, 92.0)

	var sc := int(g_hud.get("score", 0))
	var cx := box.position.x + 150.0
	_text(Vector2(cx, box.position.y + 20.0), "SCORE %05d" % sc, 15, Color("fbbf24") if fin else GREEN, 155.0)

	var n_cp := int(g_hud.get("next_cp", 0))
	var tot_cp := int(g_hud.get("total_cp", 5))
	for i in range(tot_cp):
		var rc := Vector2(cx + 6.0 + float(i) * 18.0, box.position.y + 32.0)
		var dot_col := GREEN if i < n_cp else (AMBER if i == n_cp and not fin else Color("2c4557"))
		if i < n_cp:
			draw_circle(rc, 4.8, dot_col)
		else:
			draw_arc(rc, 4.8, 0.0, TAU, 16, dot_col, 1.8, true)
			if i == n_cp and not fin:
				draw_circle(rc, 2.0, AMBER)
	var hc := Vector2(cx + 6.0 + float(tot_cp) * 18.0 + 3.0, box.position.y + 32.0)
	var home_ready := n_cp >= tot_cp and not fin
	draw_circle(hc, 6.0, Color("fbbf24") if home_ready else Color("172b39"))
	draw_arc(hc, 6.0, 0.0, TAU, 16, AMBER if home_ready else Color("3b5769"), 1.3, true)
	_text(hc + Vector2(-3.0, 3.0), "H", 8, Color("0a1720") if home_ready else MUTED)

	var cp_msg := "MEDALHA %s" % str(g_hud.get("medal", "CONCLUÍDO")) if fin else ("POUSE NO HOME! (%.0fm)" % float(g_hud.get("next_cp_dist", 0.0)) if n_cp >= tot_cp else "ANEL %d/%d • %.0fm" % [n_cp + 1, tot_cp, float(g_hud.get("next_cp_dist", 0.0))])
	_text(Vector2(cx, box.position.y + 47.0), cp_msg, 10, AMBER if home_ready else INK, 165.0)

	var unlim := bool(g_hud.get("unlimited_time", false))
	var rx := box.position.x + 332.0
	if unlim:
		_text(Vector2(rx, box.position.y + 26.0), _format_rec(float(g_hud.get("elapsed_s", 0.0))), 20, CYAN, 98.0)
		_text(Vector2(rx, box.position.y + 43.0), "CURSO LIVRE", 10, MUTED, 98.0)
	else:
		var t_left := float(g_hud.get("time_left_s", 120.0))
		var t_col := RED if t_left <= 15.0 else (AMBER if t_left <= 30.0 else INK)
		_text(Vector2(rx, box.position.y + 26.0), _format_rec(t_left), 20, t_col, 98.0)
		var best_sc := int(g_hud.get("best_score", 0))
		if sc > best_sc and sc > 0:
			_text(Vector2(rx, box.position.y + 43.0), "★ RECORDE!", 10, Color("fbbf24"), 98.0)
		else:
			_text(Vector2(rx, box.position.y + 43.0), "REC %d" % best_sc, 10, MUTED, 98.0)

func _draw_game_waypoint(w: float, h: float, g_hud: Dictionary) -> void:
	if bool(g_hud.get("finished", false)) or not g_hud.has("target_screen_pos"):
		return
	var spos: Vector2 = g_hud.get("target_screen_pos", Vector2.ZERO)
	var in_front := bool(g_hud.get("target_in_front", false))
	var label := str(g_hud.get("target_label", ""))
	var is_home := int(g_hud.get("next_cp", 0)) >= int(g_hud.get("total_cp", 5))
	var col := Color("fbbf24") if is_home else CYAN
	var pad := 44.0
	var top_safe := 120.0
	var bot_safe := h - 115.0
	var inside := in_front and spos.x >= pad and spos.x <= w - pad and spos.y >= top_safe and spos.y <= bot_safe
	if inside:
		var r := 11.0
		var pts := PackedVector2Array([
			spos + Vector2(0.0, -r),
			spos + Vector2(r, 0.0),
			spos + Vector2(0.0, r),
			spos + Vector2(-r, 0.0),
			spos + Vector2(0.0, -r),
		])
		draw_polyline(pts, col, 2.0, true)
		draw_circle(spos, 2.5, col)
		_text(spos + Vector2(14.0, 4.0), label, 11, col)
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
			clampf(center.y + dir.y * (h * 0.40), top_safe, bot_safe)
		)
		var perp := Vector2(-dir.y, dir.x)
		var arrow := PackedVector2Array([
			edge + dir * 11.0,
			edge - dir * 5.0 + perp * 6.5,
			edge - dir * 5.0 - perp * 6.5,
		])
		draw_colored_polygon(arrow, col)
		_text(edge + Vector2(-34.0, 18.0), label, 10, col)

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
		var y := 152.0 - age * 22.0 - float(popups.size() - 1 - i) * 18.0
		_text(Vector2(w * 0.5 - 120.0, y), txt, 13, col, 240.0)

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
	var world_str := str(data.get("world_id", "LEGACY"))
	var g_hud: Dictionary = data.get("game", {})
	var m_hud: Dictionary = data.get("mission", {})
	var game_active := bool(g_hud.get("active", false))
	var mission_active := bool(m_hud.get("active", false))
	var banner_active := game_active or mission_active
	var game_modal_open := bool(data.get("game_modal_open", false))
	var show_game_hud := banner_active and not game_modal_open

	if photo_flash > 0.01:
		draw_rect(Rect2(0, 0, w, h), Color(1.0, 1.0, 1.0, photo_flash * 0.25), true)

	# Slim DJI Fly top status strip (38px tall)
	_panel(Rect2(12, 10, w - 24, 38), Color("2b4354"), 0.86)
	var mode_col := AMBER if mode_str == "SPORT" else (CYAN if mode_str == "CINE" else GREEN)
	_text(Vector2(24, 34), mode_str, 13, mode_col)
	var state_txt := "ARMADO" if armed else ("HOLD" if airborne else "PRONTO")
	var state_col := GREEN if armed else AMBER
	if recording:
		draw_circle(Vector2(98, 29), 4.5, RED)
		state_txt = "REC " + _format_rec(float(data.get("record_elapsed", 0.0)))
		state_col = RED
	elif rth_active:
		state_txt = "RTH (" + str(data.get("rth_phase", "")) + ")"
		state_col = AMBER
	elif flight_pause:
		state_txt = "PAUSE"
		state_col = AMBER
	elif focus_locked:
		state_txt = "AF LOCK"
		state_col = GREEN
	_text(Vector2(108 if recording else 92, 34), state_txt, 12, state_col)

	var ac_online := bool(data.get("academy_online", false))
	var ac_mode := str(data.get("academy_mode", ""))
	var ac_label := str(data.get("academy_mode_label", "LOCAL"))
	var ctx_txt := ""
	var ctx_col := CYAN
	if mission_active or game_active:
		ctx_txt = "%s • GAME • %s" % [world_str, str(data.get("wind_profile", "BRISA"))]
		ctx_col = GREEN
	elif ac_online:
		ctx_txt = "%s • %s" % [world_str, ac_label]
		ctx_col = _academy_color(ac_mode)
	else:
		ctx_txt = "%s • %s" % [world_str, str(data.get("scenario", "LIVRE"))]
	var mp_hud: Dictionary = data.get("mp", {})
	if bool(mp_hud.get("in_room", false)):
		ctx_txt += " • SALA %s (%dP)" % [str(mp_hud.get("room_code", "")), int(mp_hud.get("peer_count", 0)) + 1]
	_text(Vector2(198, 34), "%s  •  CAM %s" % [ctx_txt, str(data.get("camera", ""))], 11, ctx_col, maxf(120.0, w - 815.0))

	# Right status icons inside top strip
	var sx := w - 585.0
	var wspd := float(data.get("wind_speed_ms", 0.0))
	var gust_on := bool(data.get("gust_active", false))
	var wind_txt := "VENTO %.1f m/s%s" % [wspd, " • RAJADA!" if gust_on else ""]
	_text(Vector2(sx, 34), wind_txt, 11, AMBER if (gust_on or wspd >= 8.0) else MUTED)
	var apas_txt := "APAS OFF" if (not apas_on or mode_str == "SPORT") else "APAS ON"
	_text(Vector2(sx + 152.0, 34), apas_txt, 11, AMBER if (not apas_on or mode_str == "SPORT") else GREEN)
	var gnss_txt := "GNSS %d" % int(data.get("satellites", 18)) if gnss_on else "ATTI"
	_text(Vector2(sx + 226.0, 34), gnss_txt, 11, GREEN if gnss_on else AMBER)
	_text(Vector2(sx + 294.0, 34), "O4 %3.0f%%" % sig_pct, 11, RED if sig_pct <= 5.0 else MUTED)
	var bat_col := RED if bat_pct <= 15.0 else (AMBER if bat_pct <= 28.0 else GREEN)
	_text(Vector2(sx + 362.0, 34), "BAT %3.0f%%" % bat_pct, 12, bat_col)
	var src_str := str(data.get("source", "RC2"))
	var parallel_on := bool(data.get("parallel_active", false))
	var link_col := CYAN if parallel_on else (GREEN if (src_str == "TECLADO" or live) else (AMBER if valid else RED))
	var link_lbl := "TECLADO" if src_str == "TECLADO" else ("RC 2 • PARALELO" if parallel_on else ("RC 2" if live else ("STALE" if valid else "SEM RC2")))
	var link_x := (w - 134.0) if parallel_on else (w - 92.0)
	draw_circle(Vector2(link_x, 29.0), 4.5, link_col)
	_text(Vector2(link_x + 10.0, 34), link_lbl, 11, link_col)

	# FPV reticle
	if str(data.get("camera", "")) == "FPV":
		var cross := Vector2(w * 0.5, h * 0.5)
		draw_line(cross - Vector2(22, 0), cross - Vector2(5, 0), Color(1, 1, 1, 0.8), 1.5)
		draw_line(cross + Vector2(5, 0), cross + Vector2(22, 0), Color(1, 1, 1, 0.8), 1.5)
		draw_line(cross - Vector2(0, 10), cross + Vector2(0, 10), Color(1, 1, 1, 0.8), 1.0)

	# Proximity arcs
	var prox_dict: Dictionary = data.get("prox", {})
	if not prox_dict.is_empty():
		_draw_proximity_arcs(w, h, prox_dict)

	# Game / Mission HUD
	if show_game_hud:
		if game_active and not mission_active:
			_draw_game_waypoint(w, h, g_hud)
			_draw_game_popups(w, g_hud)
		_draw_game_scoreboard(w, g_hud, m_hud, mission_active)

	# Operational warnings & toasts (centered below top bar / game scoreboard)
	var warn_msg := ""
	var warn_col := AMBER
	var smart_cd := float(data.get("smart_rth_countdown", -1.0))
	if bool(data.get("deferred_pending", false)):
		warn_msg = "TROCA DE MUNDO/MISSÃO PENDENTE — POUSE E DESARME PARA APLICAR"
		warn_col = AMBER
	elif bool(data.get("critical_autoland", false)):
		warn_msg = "BATERIA CRÍTICA <= 10% • POUSO AUTOMÁTICO (MOVA STICKS PARA DESVIAR)"
		warn_col = RED
	elif sig_pct <= 0.5:
		warn_msg = "PERDA DE SINAL O4 • FAILSAFE EXECUTANDO"
		warn_col = RED
	elif smart_cd > 0.0:
		warn_msg = "SMART RTH EM %.0fs • BATERIA BAIXA (H OU P PARA CANCELAR)" % ceilf(smart_cd)
		warn_col = AMBER
	elif bool(data.get("rth_low_warning", false)):
		warn_msg = "ATENÇÃO RTH: ALTITUDE (%.0fm) MENOR QUE OBSTÁCULO (%.0fm)" % [float(data.get("rth_altitude_m", 20.0)), float(data.get("rth_obstacle_h", 14.0))]
		warn_col = RED
	elif bool(data.get("tree_avoiding", false)):
		warn_msg = "EVITANDO ÁRVORE • AFASTANDO DRONE (%s)" % str(data.get("tree_avoid_name", "ÁRVORE"))
		warn_col = AMBER
	elif bool(data.get("apas_braking", false)):
		warn_msg = "APAS ATIVO • FREIO ANTI-COLISÃO (%s)" % str(prox_dict.get("nearest_name", "OBSTÁCULO"))
		warn_col = AMBER
	elif bool(data.get("high_wind_warning", false)):
		warn_msg = "VENTO FORTE (%.1f m/s) • RESERVA RTH %.0f%%" % [wspd, float(data.get("rth_reserve_pct", 18.0))]
		warn_col = AMBER

	var alert_y := 114.0 if show_game_hud else 58.0
	if not warn_msg.is_empty():
		_panel(Rect2(w * 0.5 - 260, alert_y, 520, 28), warn_col, 0.90)
		_text(Vector2(w * 0.5 - 246, alert_y + 19.0), warn_msg, 11, warn_col, 492)

	var toast := str(data.get("toast", ""))
	if not toast.is_empty():
		var toast_y := alert_y + (32.0 if not warn_msg.is_empty() else 0.0)
		_panel(Rect2(w * 0.5 - 195, toast_y, 390, 28), CYAN, 0.88)
		_text(Vector2(w * 0.5 - 180, toast_y + 19.0), toast, 11, CYAN, 360)

	var cp_msg := str(data.get("copilot_callout", ""))
	if not cp_msg.is_empty():
		var cp_y := alert_y + (64.0 if (not warn_msg.is_empty() and not toast.is_empty()) else (32.0 if (not warn_msg.is_empty() or not toast.is_empty()) else 0.0))
		_panel(Rect2(w * 0.5 - 250, cp_y, 500, 28), CYAN, 0.90)
		_text(Vector2(w * 0.5 - 236, cp_y + 19.0), "CO-PILOT: " + cp_msg, 11, CYAN, 472)

	var qm_prog := float(data.get("quick_menu_progress", 0.0))
	var csc_prog_hud := float(data.get("csc_progress", 0.0))
	var arm_prog_hud := float(data.get("rc2_arm_progress", 0.0))
	if qm_prog > 0.04:
		var qm_rect := Rect2(w * 0.5 - 150.0, alert_y, 300.0, 26.0)
		_panel(qm_rect, CYAN, 0.92)
		_text(Vector2(w * 0.5 - 134.0, alert_y + 18.0), "ABRINDO MENU RC 2... %d%%" % int(roundf(qm_prog * 100.0)), 11, CYAN, 268.0)
	elif csc_prog_hud > 0.04:
		var csc_rect := Rect2(w * 0.5 - 155.0, alert_y, 310.0, 26.0)
		_panel(csc_rect, AMBER, 0.92)
		_text(Vector2(w * 0.5 - 140.0, alert_y + 18.0), "CSC ARMANDO / DESARMANDO... %d%%" % int(roundf(csc_prog_hud * 100.0)), 11, AMBER, 280.0)
	elif arm_prog_hud > 0.04:
		var arm_rect := Rect2(w * 0.5 - 155.0, alert_y, 310.0, 26.0)
		_panel(arm_rect, GREEN, 0.92)
		_text(Vector2(w * 0.5 - 140.0, alert_y + 18.0), "%s %d%%" % [str(data.get("rc2_arm_hint", "ARMANDO...")), int(roundf(arm_prog_hud * 100.0))], 11, GREEN, 280.0)

	# Bottom-left Tactical Minimap + Compact Telemetry + Status Pill
	var bottom_pad := 48.0 if details else 0.0
	if not game_modal_open:
		_draw_minimap(Rect2(16, h - 182 - bottom_pad, 166, 166))

		var telem_rect := Rect2(194, h - 54 - bottom_pad, 488, 38)
		_panel(telem_rect, Color("2b4354"), 0.86)
		var alt_v := float(data.get("alt", 0.0))
		var dst_v := float(data.get("distance", 0.0))
		var spd_v := float(data.get("speed", 0.0))
		var hdg_v := int(data.get("heading", 0.0))
		_text(
			Vector2(208, telem_rect.position.y + 24.0),
			"ALT %.1fm   DIST %.1fm   VEL %.1f m/s   RUMO %03d°   GIMB %+.0f°   ZOOM %.1fx" % [alt_v, dst_v, spd_v, hdg_v, gimbal_deg, zoom_factor],
			11,
			INK,
			462.0
		)

		var msg := "CONTROLE ATIVO" if armed else ("HOLD • centralize e rearme" if airborne else ("STICK ↑ (0,5s) ou CSC p/ decolar • Dials: RTH/Pause/Foto/REC • 2 Dials: Menu" if src_str == "RC2" else "ESPAÇO • armar com sticks neutros"))
		if show_game_hud and ((game_active and str(g_hud.get("phase", "")) == "PLAYING" and not bool(g_hud.get("started", false)) and not bool(g_hud.get("finished", false))) or (mission_active and not bool(m_hud.get("started", false)) and not bool(m_hud.get("finished", false)))):
			msg = "PRONTO, %s! ARME (ESPAÇO / CSC) E DECOLE" % str(g_hud.get("player_name", "PILOTO"))
		elif rth_active:
			msg = "RTH (%s) • mova sticks ou H/P para retomar" % str(data.get("rth_phase", ""))
		elif flight_pause:
			msg = "FLIGHT PAUSE • freio ativo (P ou mova sticks)"
		elif src_str == "RC2" and not live:
			msg = "RC 2 sem amostra válida • verifique a bridge"
		elif not str(data.get("debrief", "")).is_empty() and not airborne:
			msg = str(data.get("debrief", ""))
		var status_rect := Rect2(194, h - 90 - bottom_pad, 488, 28)
		_panel(status_rect, GREEN if (armed and not rth_active and not flight_pause) else Color("2b4354"), 0.84)
		_text(Vector2(208, status_rect.position.y + 19.0), msg, 11, GREEN if (armed and not rth_active and not flight_pause) else AMBER, 462.0)

	# Optional F1 Technical Diagnostics (RC 2 stick monitor & hotkey legend)
	if details:
		var trig_mode := str(data.get("dial_trigger_mode", "off"))
		var box_h := 326.0 if trig_mode != "off" else 292.0
		_panel(Rect2(w - 256, 56, 244, box_h))
		_text(Vector2(w - 240, 78), "DIAGNÓSTICO RC 2  /  " + str(data.get("stick_mode", "mode2")).to_upper(), 11, CYAN)
		var a: Vector4 = data.get("raw_axes", Vector4.ZERO) if live else Vector4.ZERO
		_stick(Vector2(w - 189, 130), Vector2(a.w, a.z), "YAW / VERT", live)
		_stick(Vector2(w - 83, 130), Vector2(a.x, a.y), "ROLL / PITCH", live)
		var dials: Vector2 = data.get("dials", Vector2.ZERO)
		_draw_dial_bar(Vector2(w - 240, 202), 96, dials.x, "DIAL L (GIMB)", live)
		_draw_dial_bar(Vector2(w - 126, 202), 96, dials.y, "DIAL R (ZOOM)", live)
		var csc_prog := float(data.get("csc_progress", 0.0))
		if csc_prog > 0.0:
			_text(Vector2(w - 240, 232), "CSC: %d%%" % int(csc_prog * 100), 11, AMBER)
		_text(Vector2(w - 240, 252), "C1: %s" % str(data.get("c1_action", "")), 10, MUTED, 212)
		_text(Vector2(w - 240, 268), "C2: %s" % str(data.get("c2_action", "")), 10, MUTED, 212)
		_text(Vector2(w - 240, 290), "Pacote: %s  •  %s" % [str(data.get("packet", -1)), str(data.get("age", "—"))], 11, MUTED)
		var op_env_d: Dictionary = data.get("op_env", {})
		var lim_fps := int(op_env_d.get("max_fps", 60))
		var lim_txt := "Livre" if lim_fps == 0 else "%d" % lim_fps
		var scr_num := int(op_env_d.get("screen_number", 1))
		var foc_txt := "ON" if bool(data.get("window_focused", true)) else "OFF"
		_text(Vector2(w - 240, 310), "FPS: %s (%.1fms/%s) • M%d • Foco:%s" % [str(data.get("fps", 0)), float(data.get("frame_time_ms", 16.6)), lim_txt, scr_num, foc_txt], 10, CYAN if bool(data.get("parallel_active", false)) else MUTED, 224)
		if trig_mode != "off":
			var prefix := "FLICK" if trig_mode == "flick" else "BTN"
			_text(Vector2(w - 240, 334), "%s R+: Foto • R-: REC" % prefix, 10, CYAN, 212)
			_text(Vector2(w - 240, 350), "%s L-: Home • L+: Pause" % prefix, 10, CYAN, 212)

		_panel(Rect2(16, h - 52, w - 32, 38))
		_text(
			Vector2(26, h - 28),
			"1 RC2  2 Tecl  Esp/CSC Armar  H Home  U SetHome  P Pause  K Foto  V Film  N Desaf  B Vento  T GNSS  O APAS  L Som  F6 Áudio  F7 Mundo  F8 Amb  F9 MenuRC2  F4 Game  F5 Hall  F1 Diag",
			10,
			INK,
			w - 52
		)
