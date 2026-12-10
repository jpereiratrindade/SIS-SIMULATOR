extends Node3D
## Initial P0 SISTER Arena (100x100 m) with obstacle-free corridor, pad, and corner pylons.

var obstacles: Array[Dictionary] = []
var home_marker := Node3D.new()
var windsock_pivot := Node3D.new()

func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.75, emissive: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	if emissive:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 1.4
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	n.mesh = m
	n.material_override = mat
	parent.add_child(n)
	n.position = pos
	return n

func _cyl(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	n.mesh = m
	n.material_override = mat
	parent.add_child(n)
	n.position = pos
	return n

func build_world(env: Environment, sun: DirectionalLight3D) -> Dictionary:
	obstacles = []
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("1f4f78")
	sky_mat.sky_horizon_color = Color("9cc6de")
	sky_mat.ground_bottom_color = Color("182430")
	sky_mat.ground_horizon_color = Color("3a5368")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_energy = 0.72
	sun.light_color = Color("fff5e4")
	sun.light_energy = 1.1

	var deck_mat := _mat(Color("16222e"), 0.1, 0.85)
	var line_mat := _mat(Color("38bdf8"), 0.0, 0.4, true)
	var border_mat := _mat(Color("f59e0b"), 0.0, 0.4, true)
	var dark_mat := _mat(Color("22303d"), 0.25, 0.55)
	var gold_mat := _mat(Color("e8b84f"), 0.1, 0.4, true)
	var pylon_mat := _mat(Color("4c5e70"), 0.4, 0.5)

	# 100x100 m Arena deck + outer turf skirt
	_box(self, Vector3(360, 0.14, 360), Vector3(0, -0.09, 0), _mat(Color("2d4234")))
	_box(self, Vector3(100, 0.06, 100), Vector3(0, -0.03, 0), deck_mat)

	# Runway axis & grid markers
	_box(self, Vector3(0.22, 0.02, 86.0), Vector3(0, 0.005, -24.0), line_mat)
	for z in [-48.0, -32.0, -16.0, 0.0, 16.0, 32.0]:
		_box(self, Vector3(92.0, 0.015, 0.12), Vector3(0, 0.004, z), dark_mat)
	for x in [-48.0, 48.0]:
		_box(self, Vector3(0.28, 0.02, 96.0), Vector3(x, 0.01, 0.0), border_mat)
	for z in [-48.0, 48.0]:
		_box(self, Vector3(96.0, 0.02, 0.28), Vector3(0.0, 0.01, z), border_mat)

	# Arena launch pad
	_cyl(self, 2.0, 0.04, Vector3(0, 0.02, 0), gold_mat)
	_cyl(self, 1.82, 0.045, Vector3(0, 0.025, 0), dark_mat)
	_box(self, Vector3(0.2, 0.02, 1.4), Vector3(-0.42, 0.055, 0), line_mat)
	_box(self, Vector3(0.2, 0.02, 1.4), Vector3(0.42, 0.055, 0), line_mat)
	_box(self, Vector3(0.84, 0.02, 0.2), Vector3(0, 0.055, 0), line_mat)

	# 4 corner perimeter pylons (clean of central corridor)
	for idx in range(4):
		var px := 42.0 if idx % 2 == 0 else -42.0
		var pz := 42.0 if idx < 2 else -42.0
		_cyl(self, 0.45, 10.0, Vector3(px, 5.0, pz), pylon_mat)
		_box(self, Vector3(0.9, 0.5, 0.9), Vector3(px, 10.2, pz), border_mat)
		obstacles.append({
			"name": "Torre Arena #%d" % (idx + 1),
			"type": "cylinder",
			"center": Vector3(px, 0.0, pz),
			"radius": 0.85,
			"height": 10.5,
		})

	# Dynamic Home marker
	add_child(home_marker)
	_cyl(home_marker, 0.72, 0.03, Vector3(0, 0.05, 0), line_mat)
	home_marker.position = Vector3.ZERO

	# Arena windsock
	_cyl(self, 0.06, 2.6, Vector3(5.2, 1.3, -2.5), pylon_mat)
	add_child(windsock_pivot)
	windsock_pivot.position = Vector3(5.2, 2.55, -2.5)
	var sock := _box(windsock_pivot, Vector3(0.2, 0.2, 0.85), Vector3(0, -0.35, 0.4), _mat(Color("ff6b35"), 0.0, 0.6))
	sock.rotation.x = 0.35

	return {
		"world_id": "ARENA",
		"revision": 1,
		"title": "SISTER Arena",
		"home_pos": Vector3(0.0, 0.25, 0.0),
		"floor_y": 0.25,
		"bounds_min": Vector3(-50.0, 0.0, -50.0),
		"bounds_max": Vector3(50.0, 60.0, 50.0),
		"obstacles": obstacles,
		"targets": [],
	}

func set_home_marker(pos: Vector3) -> void:
	home_marker.position = Vector3(pos.x, 0.0, pos.z)

func update_windsock(wind_vec: Vector3) -> void:
	var spd := Vector2(wind_vec.x, wind_vec.z).length()
	if spd < 0.2:
		windsock_pivot.rotation.x = -0.95
		return
	windsock_pivot.rotation.y = atan2(wind_vec.x, wind_vec.z)
	windsock_pivot.rotation.x = lerpf(-0.9, 0.3, clampf(spd / 12.0, 0.0, 1.0))
