extends Node3D
## WORLD-01: Horizontes do Pampa (400x400 m) — campo nativo sul-brasileiro, dois potreiros,
## açude não pousável, referências campestres e 17 bovinos low-poly com IDs estáveis.

var obstacles: Array[Dictionary] = []
var targets: Array[Dictionary] = []
var no_land_zones: Array[Dictionary] = []
var home_marker := Node3D.new()
var windsock_pivot := Node3D.new()

func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.85, emissive: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	if emissive:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 1.2
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_y_deg: float = 0.0) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	n.mesh = m
	n.material_override = mat
	parent.add_child(n)
	n.position = pos
	n.rotation_degrees.y = rot_y_deg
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

func _build_fence_line(p0: Vector3, p1: Vector3, wood: Material, wire: Material, name_prefix: String) -> void:
	var span := p1 - p0
	var length := span.length()
	if length < 1.0:
		return
	var steps := maxi(2, int(round(length / 5.0)))
	var ang := rad_to_deg(atan2(span.x, span.z))
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var p := p0.lerp(p1, t)
		_cyl(self, 0.07, 1.25, Vector3(p.x, 0.62, p.z), wood)
	var mid := p0.lerp(p1, 0.5)
	for rail_y in [0.45, 0.85, 1.15]:
		_box(self, Vector3(0.04, 0.05, length), Vector3(mid.x, rail_y, mid.z), wire, ang)
	if absf(span.x) >= absf(span.z):
		obstacles.append({
			"name": name_prefix,
			"kind": "fence",
			"type": "box",
			"center": Vector3(mid.x, 0.65, mid.z),
			"half_extents": Vector3(length * 0.5, 0.65, 0.25),
		})
	else:
		obstacles.append({
			"name": name_prefix,
			"kind": "fence",
			"type": "box",
			"center": Vector3(mid.x, 0.65, mid.z),
			"half_extents": Vector3(0.25, 0.65, length * 0.5),
		})

func _build_bovine(bov_id: String, pos: Vector3, yaw_deg: float, coat: Color, mark: Color, label_text: String, primary: bool) -> void:
	var root := Node3D.new()
	root.name = bov_id
	root.position = pos
	root.rotation_degrees.y = yaw_deg
	add_child(root)

	var coat_mat := _mat(coat, 0.0, 0.88)
	var mark_mat := _mat(mark, 0.0, 0.86)
	var horn_mat := _mat(Color("d6cab2"), 0.0, 0.75)

	# Torso, neck & head, muzzle, 4 legs
	_box(root, Vector3(0.76, 0.68, 1.65), Vector3(0.0, 0.78, 0.0), coat_mat)
	_box(root, Vector3(0.78, 0.34, 0.58), Vector3(0.0, 0.92, -0.05), mark_mat)
	_box(root, Vector3(0.42, 0.42, 0.52), Vector3(0.0, 0.98, 0.98), coat_mat)
	_box(root, Vector3(0.30, 0.22, 0.24), Vector3(0.0, 0.86, 1.30), mark_mat)
	for lx in [-0.24, 0.24]:
		for lz in [-0.58, 0.58]:
			_box(root, Vector3(0.14, 0.52, 0.14), Vector3(lx, 0.26, lz), coat_mat)
	for hx in [-0.24, 0.24]:
		_box(root, Vector3(0.18, 0.07, 0.07), Vector3(hx, 1.18, 0.98), horn_mat)

	targets.append({
		"id": bov_id,
		"type": "bovine",
		"label": label_text,
		"pos": pos + Vector3(0.0, 0.75, 0.0),
		"radius": 1.35,
		"primary": primary,
	})

func build_world(env: Environment, sun: DirectionalLight3D) -> Dictionary:
	obstacles = []
	targets = []
	no_land_zones = []

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("3b78a8")
	sky_mat.sky_horizon_color = Color("c9dceb")
	sky_mat.ground_bottom_color = Color("5a633b")
	sky_mat.ground_horizon_color = Color("9aa36c")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_energy = 0.78
	sun.light_color = Color("fff6e3")
	sun.light_energy = 1.18

	var grass_base := _mat(Color("687844"), 0.0, 0.95)
	var grass_patch_a := _mat(Color("7d8b4e"), 0.0, 0.94)
	var grass_patch_b := _mat(Color("9c945c"), 0.0, 0.94)
	var dirt_mat := _mat(Color("8c6b48"), 0.0, 0.92)
	var water_mat := _mat(Color("2d6278"), 0.12, 0.25)
	var wood_mat := _mat(Color("6f553b"), 0.0, 0.88)
	var wire_mat := _mat(Color("5c665f"), 0.25, 0.70)
	var dark_mat := _mat(Color("243139"), 0.15, 0.70)
	var gold_mat := _mat(Color("e8b84f"), 0.1, 0.45, true)
	var roof_mat := _mat(Color("8f4938"), 0.05, 0.78)
	var wall_mat := _mat(Color("c9c0ab"), 0.0, 0.86)
	var steel_mat := _mat(Color("7b8794"), 0.4, 0.5)
	var leaf_a := _mat(Color("4a6234"), 0.0, 0.9)
	var leaf_b := _mat(Color("667d41"), 0.0, 0.9)

	# 400x400 m native grassland floor + visual pasture patches
	_box(self, Vector3(400.0, 0.16, 400.0), Vector3(0.0, -0.08, 0.0), grass_base)
	var rng := RandomNumberGenerator.new()
	rng.seed = 202601
	for i in range(28):
		var px := rng.randf_range(-170.0, 170.0)
		var pz := rng.randf_range(-170.0, 170.0)
		var sx := rng.randf_range(18.0, 44.0)
		var sz := rng.randf_range(18.0, 44.0)
		_box(self, Vector3(sx, 0.02, sz), Vector3(px, 0.004, pz), grass_patch_a if i % 2 == 0 else grass_patch_b, rng.randf_range(0.0, 35.0))

	# Dirt track
	_box(self, Vector3(5.0, 0.025, 220.0), Vector3(-6.0, 0.008, -70.0), dirt_mat)
	_box(self, Vector3(140.0, 0.025, 4.6), Vector3(-4.0, 0.008, -14.0), dirt_mat)

	# Launch pad at origin
	_cyl(self, 1.85, 0.04, Vector3(0.0, 0.02, 0.0), gold_mat)
	_cyl(self, 1.68, 0.045, Vector3(0.0, 0.025, 0.0), dark_mat)
	var white_mat := _mat(Color("f1f3ea"), 0.0, 0.8)
	_box(self, Vector3(0.18, 0.02, 1.2), Vector3(-0.35, 0.052, 0.0), white_mat)
	_box(self, Vector3(0.18, 0.02, 1.2), Vector3(0.35, 0.052, 0.0), white_mat)
	_box(self, Vector3(0.70, 0.02, 0.18), Vector3(0.0, 0.052, 0.0), white_mat)

	# Discontinuous pasture fences with open gates (potreiro leste & potreiro oeste)
	_build_fence_line(Vector3(10.0, 0.0, -18.0), Vector3(36.0, 0.0, -18.0), wood_mat, wire_mat, "Cerca Potreiro Leste Sul-A")
	_build_fence_line(Vector3(44.0, 0.0, -18.0), Vector3(78.0, 0.0, -18.0), wood_mat, wire_mat, "Cerca Potreiro Leste Sul-B")
	_build_fence_line(Vector3(78.0, 0.0, -18.0), Vector3(78.0, 0.0, -84.0), wood_mat, wire_mat, "Cerca Potreiro Leste Dir")
	_build_fence_line(Vector3(10.0, 0.0, -84.0), Vector3(78.0, 0.0, -84.0), wood_mat, wire_mat, "Cerca Potreiro Leste Norte")
	_build_fence_line(Vector3(10.0, 0.0, -18.0), Vector3(10.0, 0.0, -84.0), wood_mat, wire_mat, "Cerca Potreiro Leste Esq")

	_build_fence_line(Vector3(-78.0, 0.0, -18.0), Vector3(-48.0, 0.0, -18.0), wood_mat, wire_mat, "Cerca Potreiro Oeste Sul-A")
	_build_fence_line(Vector3(-38.0, 0.0, -18.0), Vector3(-12.0, 0.0, -18.0), wood_mat, wire_mat, "Cerca Potreiro Oeste Sul-B")
	_build_fence_line(Vector3(-78.0, 0.0, -18.0), Vector3(-78.0, 0.0, -84.0), wood_mat, wire_mat, "Cerca Potreiro Oeste Esq")
	_build_fence_line(Vector3(-78.0, 0.0, -84.0), Vector3(-12.0, 0.0, -84.0), wood_mat, wire_mat, "Cerca Potreiro Oeste Norte")
	_build_fence_line(Vector3(-12.0, 0.0, -18.0), Vector3(-12.0, 0.0, -84.0), wood_mat, wire_mat, "Cerca Potreiro Oeste Dir")

	# Non-landable pond (Açude visual)
	var pond_center := Vector3(-42.0, 0.0, -54.0)
	_cyl(self, 16.0, 0.03, Vector3(pond_center.x, 0.015, pond_center.z), dirt_mat)
	_cyl(self, 14.5, 0.04, Vector3(pond_center.x, 0.025, pond_center.z), water_mat)
	no_land_zones.append({
		"name": "Açude do Pampa",
		"type": "circle",
		"center": pond_center,
		"radius": 14.5,
	})

	# Orientation landmark 1: Capão arbóreo (5 native trees)
	var capao_pos := Vector3(56.0, 0.0, -70.0)
	for ti in range(5):
		var tx := capao_pos.x + cos(float(ti) * 1.25) * 4.5
		var tz := capao_pos.z + sin(float(ti) * 1.25) * 4.5
		var th := 3.6 + float(ti % 3) * 0.8
		_cyl(self, 0.22, th, Vector3(tx, th * 0.5, tz), wood_mat)
		_cyl(self, 2.2, 2.6, Vector3(tx, th + 0.9, tz), leaf_a if ti % 2 == 0 else leaf_b)
		obstacles.append({
			"name": "Capão Pampa #%d" % (ti + 1),
			"kind": "tree",
			"type": "cylinder",
			"center": Vector3(tx, 0.0, tz),
			"radius": 2.0,
			"canopy_radius": 2.4,
			"trunk_radius": 0.30,
			"canopy_bottom": th - 0.5,
			"canopy_top": th + 2.2,
			"height": th + 2.2,
		})

	# Orientation landmark 2: Galpão campeiro
	var shed_pos := Vector3(-56.0, 0.0, -24.0)
	_box(self, Vector3(12.0, 4.4, 8.0), Vector3(shed_pos.x, 2.2, shed_pos.z), wall_mat)
	_box(self, Vector3(13.0, 1.2, 9.0), Vector3(shed_pos.x, 4.9, shed_pos.z), roof_mat)
	obstacles.append({
		"name": "Galpão Campeiro",
		"kind": "building",
		"type": "box",
		"center": Vector3(shed_pos.x, 2.8, shed_pos.z),
		"half_extents": Vector3(6.6, 2.8, 4.6),
	})

	# Orientation landmark 3: Bebedouro
	var trough_pos := Vector3(22.0, 0.0, -46.0)
	_cyl(self, 2.1, 0.95, Vector3(trough_pos.x, 0.48, trough_pos.z), steel_mat)
	_cyl(self, 1.85, 0.98, Vector3(trough_pos.x, 0.50, trough_pos.z), water_mat)
	obstacles.append({
		"name": "Bebedouro Potreiro",
		"type": "cylinder",
		"center": trough_pos,
		"radius": 2.1,
		"height": 1.1,
	})

	# MultiMesh herbaceous grass tufts (zero individual physics nodes)
	var tuft_mesh := BoxMesh.new()
	tuft_mesh.size = Vector3(0.28, 0.42, 0.28)
	tuft_mesh.material = _mat(Color("879450"), 0.0, 0.95)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tuft_mesh
	mm.instance_count = 450
	var placed := 0
	var guard := 0
	while placed < 450 and guard < 2000:
		guard += 1
		var gx := rng.randf_range(-155.0, 155.0)
		var gz := rng.randf_range(-155.0, 155.0)
		if Vector2(gx, gz).length() < 6.0:
			continue
		if Vector2(gx - pond_center.x, gz - pond_center.z).length() < 17.5:
			continue
		if absf(gx + 6.0) < 3.5 or absf(gz + 14.0) < 3.2:
			continue
		var xf := Transform3D(Basis().rotated(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(1.0, rng.randf_range(0.7, 1.45), 1.0)), Vector3(gx, 0.20, gz))
		mm.set_instance_transform(placed, xf)
		placed += 1
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)

	# 17 deterministic low-poly cattle with stable IDs (bovine_017 is the distinctive target)
	var herd_specs := [
		["bovine_001", Vector3(18.0, 0.0, -30.0), 25.0, Color("6e472b"), Color("6e472b"), false],
		["bovine_002", Vector3(23.0, 0.0, -33.0), -40.0, Color("a66b38"), Color("f0ebe1"), false],
		["bovine_003", Vector3(28.0, 0.0, -28.0), 110.0, Color("5a3824"), Color("5a3824"), false],
		["bovine_004", Vector3(33.0, 0.0, -38.0), -15.0, Color("96582c"), Color("96582c"), false],
		["bovine_005", Vector3(41.0, 0.0, -45.0), 75.0, Color("b8834b"), Color("eae3d5"), false],
		["bovine_006", Vector3(48.0, 0.0, -35.0), 150.0, Color("4b3324"), Color("4b3324"), false],
		["bovine_007", Vector3(54.0, 0.0, -48.0), -95.0, Color("8a4d28"), Color("8a4d28"), false],
		["bovine_008", Vector3(61.0, 0.0, -56.0), 10.0, Color("70492e"), Color("e8dfcf"), false],
		["bovine_009", Vector3(36.0, 0.0, -68.0), -130.0, Color("a06535"), Color("a06535"), false],
		["bovine_010", Vector3(24.0, 0.0, -72.0), 45.0, Color("5c3d29"), Color("5c3d29"), false],
		["bovine_011", Vector3(-22.0, 0.0, -34.0), -30.0, Color("8a532d"), Color("eee7da"), false],
		["bovine_012", Vector3(-27.0, 0.0, -42.0), 85.0, Color("63412b"), Color("63412b"), false],
		["bovine_013", Vector3(-21.0, 0.0, -62.0), -70.0, Color("ab723f"), Color("ab723f"), false],
		["bovine_014", Vector3(-62.0, 0.0, -62.0), 120.0, Color("533726"), Color("533726"), false],
		["bovine_015", Vector3(-68.0, 0.0, -48.0), -15.0, Color("9c6032"), Color("efe8db"), false],
		["bovine_016", Vector3(-34.0, 0.0, -74.0), 175.0, Color("734b30"), Color("734b30"), false],
		["bovine_017", Vector3(34.0, 0.0, -56.0), -20.0, Color("1f1d1b"), Color("f3efe6"), true],
	]
	for spec in herd_specs:
		var bid: String = str(spec[0])
		var bpos: Vector3 = spec[1]
		var byaw: float = float(spec[2])
		var bcoat: Color = spec[3]
		var bmark: Color = spec[4]
		var is_prim: bool = bool(spec[5])
		var lbl := "Bovino com pelagem escura e marca clara" if is_prim else "Bovino " + bid
		_build_bovine(bid, bpos, byaw, bcoat, bmark, lbl, is_prim)

	# Dynamic Home marker & Windsock
	add_child(home_marker)
	_cyl(home_marker, 0.68, 0.03, Vector3(0.0, 0.05, 0.0), _mat(Color("59d9ef"), 0.0, 0.4, true))
	home_marker.position = Vector3.ZERO

	_cyl(self, 0.05, 2.4, Vector3(4.2, 1.2, -2.0), steel_mat)
	add_child(windsock_pivot)
	windsock_pivot.position = Vector3(4.2, 2.35, -2.0)
	var sock := _box(windsock_pivot, Vector3(0.18, 0.18, 0.8), Vector3(0.0, -0.35, 0.38), _mat(Color("ff6b35"), 0.0, 0.65))
	sock.rotation.x = 0.35

	return {
		"world_id": "PAMPA",
		"revision": 1,
		"title": "Horizontes do Pampa",
		"home_pos": Vector3(0.0, 0.25, 0.0),
		"floor_y": 0.25,
		"bounds_min": Vector3(-200.0, 0.0, -200.0),
		"bounds_max": Vector3(200.0, 80.0, 200.0),
		"obstacles": obstacles,
		"targets": targets,
		"plots": [],
		"no_land_zones": no_land_zones,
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
