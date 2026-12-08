extends Node3D
const RC = preload("res://rc_input.gd")
const MAX_ALT := 120.0
const DEAD := 0.07
var rc = RC.new()
var drone := Node3D.new()
var body := Node3D.new()
var camera := Camera3D.new()
var hud := Label.new()
var status := Label.new()
var ground: MeshInstance3D
var source := "RC2"
var armed := false
var airborne := false
var velocity := Vector3.ZERO
var heading := 0.0
var view := 0
var mode := 1
var scene_name := "Campo experimental"
var spawn := Vector3(0, 0.25, 0)
var last_input := Vector4.ZERO
var floor_y := 0.25
var speed_modes := [2.0, 6.0, 12.0]
var mode_names := ["CINE", "NORMAL", "SPORT"]

func _ready() -> void:
	add_child(rc)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("91bed9")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("dce8f1")
	e.ambient_light_energy = 0.8
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	ground = _box(self, Vector3(400, 0.15, 400), Vector3(0, -0.075, 0), Color("68834e"))
	var pad := _box(self, Vector3(3, 0.03, 3), Vector3(0, 0.015, 0), Color("66717b"))
	pad.name = "HomePad"
	_box(pad, Vector3(0.15, 0.03, 2), Vector3(0, 0.03, 0), Color.WHITE)
	_box(pad, Vector3(2, 0.03, 0.15), Vector3(0, 0.03, 0), Color.WHITE)
	for i in range(1, 7):
		_box(self, Vector3(0.4, 1.5, 0.4), Vector3(-12, 0.75, -i * 10), Color("d8c496"))
	add_child(drone)
	drone.add_child(body)
	_box(body, Vector3(0.25, 0.12, 0.36), Vector3.ZERO, Color("d6dbe0"))
	_box(body, Vector3(0.10, 0.08, 0.08), Vector3(0, -0.04, -0.20), Color("263540"))
	for x in [-1, 1]:
		for z in [-1, 1]:
			var arm := _box(body, Vector3(0.32, 0.045, 0.055), Vector3(x * 0.12, 0, z * 0.12), Color("abb3bc"))
			arm.rotation.y = -x * z * PI / 4.0
			var rotor := MeshInstance3D.new()
			var disc := CylinderMesh.new()
			disc.top_radius = 0.115
			disc.bottom_radius = 0.115
			disc.height = 0.012
			rotor.mesh = disc
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("39434c")
			rotor.material_override = mat
			body.add_child(rotor)
			rotor.position = Vector3(x * 0.24, 0.045, z * 0.24)
	add_child(camera)
	camera.current = true
	camera.far = 1200
	camera.fov = 80
	if not _load_args():
		get_tree().quit(2)
		return
	drone.position = spawn
	_build_hud()
	if "--smoke-test" in OS.get_cmdline_user_args():
		print("FLIGHT_SMOKE_READY scene=", scene_name)
		get_tree().quit(0)

func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	node.material_override = mat
	parent.add_child(node)
	node.position = pos
	return node

func _load_args() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scene="):
			var path := arg.trim_prefix("--scene=")
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			if not path.is_absolute_path() or path.get_extension().to_lower() != "glb" or doc.append_from_file(path, state) != OK:
				push_error("GLB inválido: " + path)
				return false
			var imported := doc.generate_scene(state)
			if imported == null:
				push_error("GLB sem cena")
				return false
			add_child(imported)
			ground.hide()
			get_node("HomePad").hide()
			for child in get_children():
				if child is MeshInstance3D:
					child.hide()
			scene_name = path.get_file() + " (visual; sem colisão)"

	return true

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := ColorRect.new()
	panel.color = Color(0.03, 0.07, 0.10, 0.84)
	panel.position = Vector2(12, 12)
	panel.size = Vector2(680, 150)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(panel)
	panel.add_child(hud)
	hud.position = Vector2(12, 8)
	hud.add_theme_font_size_override("font_size", 19)
	layer.add_child(status)
	status.position = Vector2(24, 170)
	status.add_theme_color_override("font_color", Color("ffdd89"))
	status.add_theme_color_override("font_shadow_color", Color.BLACK)
	status.add_theme_constant_override("shadow_offset_x", 2)
	status.add_theme_constant_override("shadow_offset_y", 2)
	var help := Label.new()
	help.text = "1 RC2 | 2 Teclado | Espaço armar/desarmar | C câmera | M modo | R reset | Esc sair\nTeclado: WASD deslocar | ↑↓ subir/descer | Q/E girar (somente fonte teclado)"
	help.add_theme_color_override("font_shadow_color", Color.BLACK)
	help.add_theme_constant_override("shadow_offset_x", 2)
	help.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(help)
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	help.position = Vector2(15, 658)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_1, KEY_2:
			if not airborne:
				source = "RC2" if event.physical_keycode == KEY_1 else "TECLADO"
				armed = false
		KEY_SPACE:
			if armed:
				armed = false
			elif (source == "TECLADO" or rc.fresh()) and _input_axes().length() < 0.12:
				armed = true
		KEY_C: view = (view + 1) % 3
		KEY_M: mode = (mode + 1) % 3
		KEY_R:
			armed = false
			airborne = false
			velocity = Vector3.ZERO
			drone.position = spawn
			heading = 0.0
		KEY_ESCAPE: get_tree().quit()

func _input_axes() -> Vector4:
	if source == "RC2":
		return rc.axes if rc.fresh() else Vector4.ZERO
	return Vector4(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)), float(Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_DOWN)), float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q)))

func _dead(x: float) -> float:
	return 0.0 if absf(x) <= DEAD else signf(x) * (absf(x) - DEAD) / (1.0 - DEAD)

func _physics_process(dt: float) -> void:
	if (source == "RC2" and not rc.fresh()) or not get_window().has_focus():
		armed = false
	last_input = _input_axes() if armed else Vector4.ZERO
	var a := Vector4(_dead(last_input.x), _dead(last_input.y), _dead(last_input.z), _dead(last_input.w))
	heading -= a.w * 1.5 * dt
	drone.rotation.y = heading
	var planar: Vector3 = Vector3(a.x, 0, -a.y).limit_length() * float(speed_modes[mode])
	planar = planar.rotated(Vector3.UP, heading)
	var target := Vector3(planar.x, a.z * 3.0, planar.z)
	if not airborne and a.z <= 0.0:
		target = Vector3.ZERO
	velocity = velocity.move_toward(target, 5.0 * dt)
	drone.position += velocity * dt
	drone.position.y = clampf(drone.position.y, floor_y, MAX_ALT)
	if drone.position.y <= floor_y and velocity.y <= 0:
		velocity.y = 0
		drone.position.y = floor_y
		airborne = false
	else:
		airborne = drone.position.y > floor_y + 0.01
	if drone.position.y >= MAX_ALT and velocity.y > 0:
		velocity.y = 0
	body.rotation.z = lerpf(body.rotation.z, -a.x * 0.22, minf(dt * 5, 1))
	body.rotation.x = lerpf(body.rotation.x, -a.y * 0.22, minf(dt * 5, 1))
	_update_camera()
	var views := ["EXTERNA", "FPV", "VLOS"]
	hud.text = "SIS-SIMULATOR | FLIGHT-EXP00-A | %s\n%s | %s | %s\nAlt. local %.1f m | Vel. %.1f m/s | Dist. %.1f m\nRoll %.2f  Pitch %.2f  Vertical %.2f  Yaw %.2f" % [scene_name, source, mode_names[mode], views[view], drone.position.y - floor_y, velocity.length(), Vector2(drone.position.x, drone.position.z).length(), a.x, a.y, a.z, a.w]
	status.text = "ARMADO" if armed else ("HOLD — rearmar com sticks neutros" if airborne else "DESARMADO — Espaço para armar")
	if source == "RC2" and not rc.fresh():
		status.text += " | RC2 sem amostra válida (modo full necessário)"

func _update_camera() -> void:
	body.visible = view != 1
	if view == 0:
		camera.position = drone.position + Vector3(0, 2.2, 5.0).rotated(Vector3.UP, heading)
		camera.look_at(drone.position + Vector3(0, 0, -1).rotated(Vector3.UP, heading))
	elif view == 1:
		camera.position = drone.position + Vector3(0, 0, -0.21).rotated(Vector3.UP, heading)
		camera.rotation = Vector3(-0.12, heading, 0)
	else:
		camera.position = Vector3(0, 1.7, 4)
		if camera.position.distance_to(drone.position) > 0.05:
			camera.look_at(drone.position)
