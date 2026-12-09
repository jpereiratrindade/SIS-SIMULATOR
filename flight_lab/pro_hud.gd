extends Control
## Display-only HUD: no flight commands or network requests.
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

	if photo_flash > 0.01:
		draw_rect(Rect2(0, 0, w, h), Color(1.0, 1.0, 1.0, photo_flash * 0.25), true)

	var link_color := GREEN if live else (AMBER if valid else RED)
	var link := "RC 2 LIVE" if live else ("RC 2 STALE" if valid else "RC 2 INDISPONÍVEL")
	_panel(Rect2(16, 16, w - 32, 66))
	_text(Vector2(32, 42), "SIS / SIMULATOR", 21)
	_text(Vector2(32, 64), "FLIGHT LAB  •  RC 2 FULL", 11, CYAN)
	_text(Vector2(265, 42), str(data.get("scene", "")), 15, INK, maxf(80, w - 760))
	_text(Vector2(265, 64), "SIMULAÇÃO  /  " + str(data.get("camera", "")) + "  •  ZOOM %.1fx" % zoom_factor, 12, MUTED)

	var badge_x := w - 585.0
	if recording:
		draw_circle(Vector2(badge_x, 37), 5, RED)
		_text(Vector2(badge_x + 10, 42), "REC " + _format_rec(float(data.get("record_elapsed", 0.0))), 12, RED)
	if rth_active:
		_text(Vector2(badge_x, 64), "RTH (" + str(data.get("rth_phase", "ACTIVE")) + ")", 12, AMBER)
	elif flight_pause:
		_text(Vector2(badge_x, 64), "FLIGHT PAUSE", 12, AMBER)
	elif focus_locked:
		_text(Vector2(badge_x, 64), "AF LOCK", 12, GREEN)

	_text(Vector2(w - 430, 43), str(data.get("source", "")) + "  /  " + str(data.get("mode", "")), 16)
	_text(Vector2(w - 430, 64), "GIMBAL %.0f°  •  FOTOS %d" % [gimbal_deg, int(data.get("photo_count", 0))], 11, MUTED)
	draw_circle(Vector2(w - 207, 37), 5, link_color)
	_text(Vector2(w - 194, 42), link, 13, link_color)
	_text(Vector2(w - 194, 64), "ARMADO" if armed else ("HOLD" if airborne else "DESARMADO"), 12, GREEN if armed else AMBER)

	_panel(Rect2(16, 96, 276, 167))
	_metric(Vector2(32, 120), "ALTITUDE LOCAL", "%.1f" % float(data.get("alt", 0)), "m  /  referência local")
	_metric(Vector2(162, 120), "VELOCIDADE", "%.1f" % float(data.get("speed", 0)), "m/s")
	draw_line(Vector2(32, 178), Vector2(274, 178), Color("324b5c"))
	_metric(Vector2(32, 198), "DISTÂNCIA HOME", "%.1f" % float(data.get("distance", 0)), "m")
	_metric(Vector2(162, 198), "RUMO LOCAL", "%03d°" % int(data.get("heading", 0)), "0 = -Z")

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

	# Gimbal pitch vertical scale on left/center-right
	var g_x := 36.0
	var g_top := h * 0.42
	var g_height := 140.0
	_panel(Rect2(16, g_top - 22, 68, g_height + 46))
	_text(Vector2(24, g_top - 4), "GIMB", 10, CYAN)
	draw_line(Vector2(g_x, g_top + 6), Vector2(g_x, g_top + g_height), Color("4b697b"), 2.0)
	var g_ratio := clampf((30.0 - gimbal_deg) / 120.0, 0.0, 1.0)
	var g_y := g_top + 6.0 + g_ratio * (g_height - 6.0)
	draw_circle(Vector2(g_x, g_y), 5.0, CYAN)
	_text(Vector2(g_x + 10, g_y + 4), "%+.0f°" % gimbal_deg, 11, INK)

	var toast := str(data.get("toast", ""))
	if not toast.is_empty():
		_panel(Rect2(w / 2 - 190, 146, 380, 32), CYAN)
		_text(Vector2(w / 2 - 174, 167), toast, 13, CYAN, 348)

	var message := "CONTROLE ATIVO" if armed else ("HOLD • centralize e rearme" if airborne else "ESPAÇO ou CSC • armar com sticks neutros")
	if rth_active:
		message = "RTH (%s) • mova os sticks ou pressione H/P para retomar controle" % str(data.get("rth_phase", ""))
	elif flight_pause:
		message = "FLIGHT PAUSE • freio ativo (P ou mova sticks para retomar)"
	elif str(data.get("source", "")) == "RC2" and not live:
		message = "RC 2 sem amostra válida • verifique a bridge e o modo full"
	_panel(Rect2(w / 2 - 270, h - 104, 540, 36))
	_text(Vector2(w / 2 - 254, h - 81), message, 13, GREEN if armed and not rth_active and not flight_pause else AMBER, 508)

	if details:
		_panel(Rect2(w - 260, 96, 244, 304))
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

	_panel(Rect2(16, h - 56, w - 32, 40))
	_text(
		Vector2(28, h - 31),
		"1 RC2  2 Teclado  Espaço/CSC Armar  C Câm  M Modo  P Pause  H RTH  G/[ / ] Gimbal  -/= Zoom  K Foto  V REC  F AF  F2/F3 C1/C2  R Reset  F1 Diag",
		12,
		INK,
		w - 56
	)
