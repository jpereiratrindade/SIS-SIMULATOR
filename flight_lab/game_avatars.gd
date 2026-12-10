extends RefCounted
## Procedural pilot avatars and vector portrait renderer for Flight Lab Game Mode.

const AVATARS: Array[Dictionary] = [
	{
		"id": "falcon",
		"name": "FALCON",
		"title": "Águia Tática",
		"accent": Color("38bdf8"),
		"bg": Color("0c2538"),
		"shell": Color("dbeafe"),
		"visor": Color("7dd3fc"),
		"style": "tactical",
	},
	{
		"id": "valkyrie",
		"name": "VALKYRIE",
		"title": "Asa Dourada",
		"accent": Color("fbbf24"),
		"bg": Color("2e220c"),
		"shell": Color("fef3c7"),
		"visor": Color("fde68a"),
		"style": "aero",
	},
	{
		"id": "nova",
		"name": "NOVA",
		"title": "Órbita Neon",
		"accent": Color("c084fc"),
		"bg": Color("241236"),
		"shell": Color("f3e8ff"),
		"visor": Color("e879f9"),
		"style": "cyber",
	},
	{
		"id": "vector",
		"name": "VECTOR",
		"title": "Engenheiro Alfa",
		"accent": Color("34d399"),
		"bg": Color("0c2921"),
		"shell": Color("d1fae5"),
		"visor": Color("6ee7b7"),
		"style": "tech",
	},
	{
		"id": "blaze",
		"name": "BLAZE",
		"title": "Turbo Sport",
		"accent": Color("fb7185"),
		"bg": Color("33121b"),
		"shell": Color("ffe4e6"),
		"visor": Color("fda4af"),
		"style": "sport",
	},
	{
		"id": "spectre",
		"name": "SPECTRE",
		"title": "Voo Noturno",
		"accent": Color("60a5fa"),
		"bg": Color("101b33"),
		"shell": Color("475569"),
		"visor": Color("93c5fd"),
		"style": "stealth",
	},
]

static func get_all() -> Array[Dictionary]:
	return AVATARS

static func is_valid_id(avatar_id: String) -> bool:
	for av in AVATARS:
		if str(av["id"]) == avatar_id:
			return true
	return false

static func get_by_id(avatar_id: String) -> Dictionary:
	for av in AVATARS:
		if str(av["id"]) == avatar_id:
			return av
	return AVATARS[0]

static func draw_avatar(canvas: CanvasItem, center: Vector2, radius: float, avatar_id: String, highlighted: bool = false) -> void:
	var av := get_by_id(avatar_id)
	var bg: Color = av["bg"]
	var accent: Color = av["accent"]
	var shell: Color = av["shell"]
	var visor: Color = av["visor"]
	var style := str(av["style"])

	if highlighted:
		canvas.draw_arc(center, radius + 3.0, 0.0, TAU, 48, Color(accent.r, accent.g, accent.b, 0.45), 2.5, true)

	canvas.draw_circle(center, radius, bg)
	canvas.draw_arc(center, radius, 0.0, TAU, 48, accent, 2.2 if highlighted else 1.5, true)

	# Shoulders arc inside lower circle
	var shoulder_pts := PackedVector2Array([
		center + Vector2(-radius * 0.68, radius * 0.66),
		center + Vector2(-radius * 0.45, radius * 0.36),
		center + Vector2(0.0, radius * 0.30),
		center + Vector2(radius * 0.45, radius * 0.36),
		center + Vector2(radius * 0.68, radius * 0.66),
	])
	canvas.draw_colored_polygon(shoulder_pts, Color(accent.r * 0.55, accent.g * 0.55, accent.b * 0.55, 0.92))

	# Helmet dome
	var head_c := center + Vector2(0.0, -radius * 0.10)
	var head_r := radius * 0.44
	canvas.draw_circle(head_c, head_r, shell)
	canvas.draw_arc(head_c, head_r, 0.0, TAU, 32, Color(0.08, 0.12, 0.18, 0.55), 1.2, true)

	# Style-specific helmet crest / comms / fins
	match style:
		"tactical":
			canvas.draw_line(head_c + Vector2(0.0, -head_r * 1.05), head_c + Vector2(0.0, -head_r * 0.45), accent, maxf(2.0, radius * 0.10), true)
			canvas.draw_line(head_c + Vector2(-head_r * 0.98, 0.0), head_c + Vector2(-head_r * 0.72, head_r * 0.45), accent, maxf(1.5, radius * 0.07), true)
		"aero":
			var fin_l := PackedVector2Array([
				head_c + Vector2(-head_r * 0.95, -head_r * 0.15),
				head_c + Vector2(-head_r * 1.25, -head_r * 0.65),
				head_c + Vector2(-head_r * 0.65, -head_r * 0.55),
			])
			var fin_r := PackedVector2Array([
				head_c + Vector2(head_r * 0.95, -head_r * 0.15),
				head_c + Vector2(head_r * 1.25, -head_r * 0.65),
				head_c + Vector2(head_r * 0.65, -head_r * 0.55),
			])
			canvas.draw_colored_polygon(fin_l, accent)
			canvas.draw_colored_polygon(fin_r, accent)
		"cyber":
			canvas.draw_arc(head_c, head_r * 1.10, -PI * 0.85, -PI * 0.15, 20, accent, maxf(1.5, radius * 0.08), true)
			canvas.draw_circle(head_c + Vector2(head_r * 0.95, 0.0), maxf(2.0, radius * 0.09), visor)
		"tech":
			canvas.draw_line(head_c + Vector2(head_r * 0.85, -head_r * 0.10), head_c + Vector2(head_r * 1.08, -head_r * 0.95), accent, maxf(1.4, radius * 0.06), true)
			canvas.draw_circle(head_c + Vector2(head_r * 1.08, -head_r * 0.95), maxf(1.6, radius * 0.07), visor)
		"sport":
			canvas.draw_line(head_c + Vector2(-head_r * 0.32, -head_r * 0.96), head_c + Vector2(-head_r * 0.12, -head_r * 0.35), accent, maxf(1.8, radius * 0.08), true)
			canvas.draw_line(head_c + Vector2(head_r * 0.32, -head_r * 0.96), head_c + Vector2(head_r * 0.12, -head_r * 0.35), accent, maxf(1.8, radius * 0.08), true)
		"stealth":
			var hood := PackedVector2Array([
				head_c + Vector2(-head_r * 0.65, -head_r * 0.80),
				head_c + Vector2(0.0, -head_r * 1.12),
				head_c + Vector2(head_r * 0.65, -head_r * 0.80),
			])
			canvas.draw_colored_polygon(hood, accent)

	# Visor / goggles
	var visor_rect := Rect2(head_c.x - head_r * 0.72, head_c.y - head_r * 0.24, head_r * 1.44, head_r * 0.50)
	if style == "tech":
		canvas.draw_circle(head_c + Vector2(-head_r * 0.34, 0.0), head_r * 0.27, Color("0b1720"))
		canvas.draw_circle(head_c + Vector2(head_r * 0.34, 0.0), head_r * 0.27, Color("0b1720"))
		canvas.draw_circle(head_c + Vector2(-head_r * 0.34, 0.0), head_r * 0.20, visor)
		canvas.draw_circle(head_c + Vector2(head_r * 0.34, 0.0), head_r * 0.20, visor)
	elif style == "stealth":
		var slit := PackedVector2Array([
			head_c + Vector2(-head_r * 0.68, -head_r * 0.14),
			head_c + Vector2(0.0, -head_r * 0.02),
			head_c + Vector2(head_r * 0.68, -head_r * 0.14),
			head_c + Vector2(head_r * 0.56, head_r * 0.18),
			head_c + Vector2(0.0, head_r * 0.10),
			head_c + Vector2(-head_r * 0.56, head_r * 0.18),
		])
		canvas.draw_colored_polygon(slit, visor)
	else:
		canvas.draw_rect(visor_rect, Color("0b1720"), true)
		var inner_v := visor_rect.grow(-maxf(1.2, radius * 0.04))
		canvas.draw_rect(inner_v, visor, true)

	# Clean specular highlight on helmet
	canvas.draw_arc(head_c, head_r * 0.78, -PI * 0.78, -PI * 0.42, 12, Color(1.0, 1.0, 1.0, 0.45), maxf(1.0, radius * 0.05), true)
