extends Node3D
const RC = preload("res://rc_input.gd")
const VisualWorld = preload("res://visual_world.gd")
const ProHUD = preload("res://pro_hud.gd")
const MAX_ALT := 120.0
const DEAD := 0.07
var rc = RC.new()
var drone := Node3D.new()
var body := Node3D.new()
var camera := Camera3D.new()
var hud := ProHUD.new()
var visuals := VisualWorld.new()
var last_view := -1
var orbit_angle := 0.0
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
	add_child(visuals)
	visuals.build_environment(e, sun, ground, pad)
	visuals.build_drone(body)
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
		call_deferred("_smoke_test")

func _smoke_test() -> void:
	if visuals.rotors.size() != 4 or not is_instance_valid(hud):
		push_error("FLIGHT_EXP00_B_SMOKE_FAILED")
		get_tree().quit(3)
		return
	for i in range(4):
		view = i
		await get_tree().physics_frame
		await get_tree().process_frame
	view = 0
	print("FLIGHT_SMOKE_READY scene=", scene_name)
	print("FLIGHT_EXP00_B_READY cameras=4 rotors=", visuals.rotors.size())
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
			visuals.hide()
			get_node("HomePad").hide()
			for child in get_children():
				if child is MeshInstance3D and child != imported:
					child.hide()
			scene_name = path.get_file() + " (visual; sem colisão)"

	return true

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)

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
		KEY_C: view = (view + 1) % 4
		KEY_F1: hud.details = not hud.details
		KEY_M: mode = (mode + 1) % 3
		KEY_R:
			armed = false
			airborne = false
			velocity = Vector3.ZERO
			drone.position = spawn
			heading = 0.0
			last_view = -1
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
	visuals.animate_rotors(dt, armed or airborne)
	_update_camera(dt)
	var views := ["EXTERNA", "FPV", "VLOS", "ORBITAL"]
	var age := "—" if rc.last_fresh < 0 else "%d ms" % (Time.get_ticks_msec() - rc.last_fresh)
	hud.update_display({
		"scene": scene_name, "source": source, "mode": mode_names[mode], "camera": views[view],
		"armed": armed, "airborne": airborne, "fresh": rc.fresh(), "valid": rc.valid,
		"packet": rc.last_packet, "age": age, "raw_axes": rc.axes, "fps": Engine.get_frames_per_second(),
		"alt": drone.position.y - floor_y, "speed": velocity.length(),
		"distance": Vector2(drone.position.x - spawn.x, drone.position.z - spawn.z).length(),
		"heading": fposmod(rad_to_deg(-heading), 360.0),
	})

func _update_camera(dt: float) -> void:
	body.visible = view != 1
	var snap := last_view != view
	last_view = view
	var weight := 1.0 if snap else 1.0 - exp(-8.0 * dt)
	if view == 0:
		camera.fov = 72
		var target := drone.position + Vector3(0, 1.65, 3.8).rotated(Vector3.UP, heading)
		camera.position = camera.position.lerp(target, weight)
		camera.look_at(drone.position + Vector3(0, 0, -0.8).rotated(Vector3.UP, heading))
	elif view == 1:
		camera.fov = 80
		camera.position = drone.position + Vector3(0, 0, -0.21).rotated(Vector3.UP, heading)
		camera.rotation = Vector3(-0.12, heading, 0)
	elif view == 2:
		camera.fov = 55
		camera.position = Vector3(0, 1.7, 4)
		if camera.position.distance_to(drone.position) > 0.05:
			camera.look_at(drone.position)
	else:
		camera.fov = 66
		orbit_angle += dt * 0.35
		var target := drone.position + Vector3(0, 1.4, 3.0).rotated(Vector3.UP, orbit_angle)
		camera.position = camera.position.lerp(target, weight)
		camera.look_at(drone.position)
