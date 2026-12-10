extends Node3D
## WORLD-02: Fazenda Experimental (400x400 m) — 6 parcelas agrícolas com tratamentos distintos,
## caminhos de serviço, galpão, mangueira, torre meteorológica de 10m e heliponto limpo.

var obstacles: Array[Dictionary] = []
var targets: Array[Dictionary] = []
var plots: Array[Dictionary] = []
var home_marker := Node3D.new()
var windsock_pivot := Node3D.new()

func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.88, emissive: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	if emissive:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 1.15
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
	var steps := maxi(2, int(round(length / 4.5)))
	var ang := rad_to_deg(atan2(span.x, span.z))
	for i in range(steps + 1):
		var p := p0.lerp(p1, float(i) / float(steps))
		_cyl(self, 0.07, 1.25, Vector3(p.x, 0.62, p.z), wood)
	var mid := p0.lerp(p1, 0.5)
	for rail_y in [0.42, 0.80, 1.12]:
		_box(self, Vector3(0.05, 0.06, length), Vector3(mid.x, rail_y, mid.z), wire, ang)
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

func _build_plot(plot_id: String, label_txt: String, center_xz: Vector2, size_xz: Vector2, soil_col: Color, row_col: Color, row_h: float, row_count: int) -> void:
	var cx := center_xz.x
	var cz := center_xz.y
	var sx := size_xz.x
	var sz := size_xz.y

	var soil_mat := _mat(soil_col, 0.0, 0.94)
	_box(self, Vector3(sx, 0.03, sz), Vector3(cx, 0.015, cz), soil_mat)

	# 4 corner boundary stakes (visual plot corners without ground-painted text)
	var stake_mat := _mat(Color("e6e1d3"), 0.0, 0.8)
	for dx in [-sx * 0.5, sx * 0.5]:
		for dz in [-sz * 0.5, sz * 0.5]:
			_cyl(self, 0.08, 0.55, Vector3(cx + dx, 0.28, cz + dz), stake_mat)

	# Crop rows via MultiMeshInstance3D (distinguishable in FPV and nadir)
	if row_count > 0:
		var row_mesh := BoxMesh.new()
		row_mesh.size = Vector3(0.65, row_h, sz - 1.6)
		row_mesh.material = _mat(row_col, 0.0, 0.90)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = row_mesh
		mm.instance_count = row_count
		var margin := 1.4
		var usable_w := sx - 2.0 * margin
		for i in range(row_count):
			var frac := 0.5 if row_count == 1 else float(i) / float(row_count - 1)
			var rx := cx - usable_w * 0.5 + frac * usable_w
			var xf := Transform3D(Basis(), Vector3(rx, 0.03 + row_h * 0.5, cz))
			mm.set_instance_transform(i, xf)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		add_child(mmi)

	var poly: Array[Vector2] = [
		Vector2(cx - sx * 0.5, cz - sz * 0.5),
		Vector2(cx + sx * 0.5, cz - sz * 0.5),
		Vector2(cx + sx * 0.5, cz + sz * 0.5),
		Vector2(cx - sx * 0.5, cz + sz * 0.5),
	]
	plots.append({
		"id": plot_id,
		"label": label_txt,
		"center": Vector3(cx, 0.0, cz),
		"size": Vector2(sx, sz),
		"polygon": poly,
	})
	targets.append({
		"id": plot_id,
		"type": "plot",
		"label": label_txt,
		"pos": Vector3(cx, 0.35, cz),
		"radius": sx * 0.5,
		"primary": false,
	})

func build_world(env: Environment, sun: DirectionalLight3D) -> Dictionary:
	obstacles = []
	targets = []
	plots = []

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("2e6da4")
	sky_mat.sky_horizon_color = Color("c5dff2")
	sky_mat.ground_bottom_color = Color("544938")
	sky_mat.ground_horizon_color = Color("8c845d")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_energy = 0.76
	sun.light_color = Color("fff6e5")
	sun.light_energy = 1.15

	var meadow_mat := _mat(Color("5d733f"), 0.0, 0.94)
	var road_mat := _mat(Color("a68b67"), 0.0, 0.92)
	var dark_mat := _mat(Color("243038"), 0.12, 0.75)
	var gold_mat := _mat(Color("e8b84f"), 0.08, 0.45, true)
	var wood_mat := _mat(Color("6f553b"), 0.0, 0.88)
	var wire_mat := _mat(Color("8a765c"), 0.05, 0.85)
	var shed_wall := _mat(Color("d1ccc0"), 0.0, 0.88)
	var shed_roof := _mat(Color("455f73"), 0.15, 0.72)
	var steel_mat := _mat(Color("7d8b96"), 0.35, 0.55)

	# 400x400 m rural pasture base
	_box(self, Vector3(400.0, 0.16, 400.0), Vector3(0.0, -0.08, 0.0), meadow_mat)

	# Service roads separating plot grid and buildings
	_box(self, Vector3(4.8, 0.02, 130.0), Vector3(-17.0, 0.008, -56.0), road_mat)
	_box(self, Vector3(4.8, 0.02, 130.0), Vector3(17.0, 0.008, -56.0), road_mat)
	_box(self, Vector3(120.0, 0.02, 4.8), Vector3(0.0, 0.008, -16.0), road_mat)
	_box(self, Vector3(120.0, 0.02, 4.8), Vector3(0.0, 0.008, -57.0), road_mat)
	_box(self, Vector3(120.0, 0.02, 4.8), Vector3(0.0, 0.008, -98.0), road_mat)
	_box(self, Vector3(145.0, 0.02, 4.4), Vector3(0.0, 0.008, -11.0), road_mat)

	# Clean Helipad at origin
	_cyl(self, 1.9, 0.04, Vector3(0.0, 0.02, 0.0), gold_mat)
	_cyl(self, 1.72, 0.045, Vector3(0.0, 0.025, 0.0), dark_mat)
	var white_mat := _mat(Color("f1f3ea"), 0.0, 0.85)
	_box(self, Vector3(0.18, 0.02, 1.2), Vector3(-0.36, 0.052, 0.0), white_mat)
	_box(self, Vector3(0.18, 0.02, 1.2), Vector3(0.36, 0.052, 0.0), white_mat)
	_box(self, Vector3(0.72, 0.02, 0.18), Vector3(0.0, 0.052, 0.0), white_mat)

	# 6 distinguishable experimental plots (plot_01..plot_06, 24x32 m each)
	_build_plot("plot_01", "Parcela 01 · Milho irrigado (T1)", Vector2(-34.0, -36.0), Vector2(24.0, 32.0), Color("5b4a36"), Color("2f6e33"), 1.05, 11)
	_build_plot("plot_02", "Parcela 02 · Soja cobertura (T2)", Vector2(0.0, -36.0), Vector2(24.0, 32.0), Color("624f38"), Color("4a8c3f"), 0.55, 14)
	_build_plot("plot_03", "Parcela 03 · Pastagem nativa (T3)", Vector2(34.0, -36.0), Vector2(24.0, 32.0), Color("6b7843"), Color("7e8d4d"), 0.30, 12)
	_build_plot("plot_04", "Parcela 04 · Preparo mínimo (T4)", Vector2(-34.0, -78.0), Vector2(24.0, 32.0), Color("70583e"), Color("997b54"), 0.22, 13)
	_build_plot("plot_05", "Parcela 05 · Trigo ciclo curto (T5)", Vector2(0.0, -78.0), Vector2(24.0, 32.0), Color("726342"), Color("bfa352"), 0.65, 15)
	_build_plot("plot_06", "Parcela 06 · Consórcio forrageiro (T6)", Vector2(34.0, -78.0), Vector2(24.0, 32.0), Color("5b503b"), Color("638f48"), 0.45, 10)

	# Equipment shed (Galpão) on the west side
	var shed_pos := Vector3(-64.0, 0.0, -24.0)
	_box(self, Vector3(14.0, 5.2, 9.0), Vector3(shed_pos.x, 2.6, shed_pos.z), shed_wall)
	_box(self, Vector3(15.2, 1.3, 10.2), Vector3(shed_pos.x, 5.8, shed_pos.z), shed_roof)
	obstacles.append({
		"name": "Galpão Fazenda",
		"kind": "building",
		"type": "box",
		"center": Vector3(shed_pos.x, 3.2, shed_pos.z),
		"half_extents": Vector3(7.6, 3.2, 5.1),
	})

	# Livestock corral (Mangueira) on the east side with gates
	var corral_c := Vector3(64.0, 0.0, -24.0)
	_build_fence_line(Vector3(56.0, 0.0, -18.0), Vector3(72.0, 0.0, -18.0), wood_mat, wire_mat, "Mangueira Sul")
	_build_fence_line(Vector3(56.0, 0.0, -30.0), Vector3(62.0, 0.0, -30.0), wood_mat, wire_mat, "Mangueira Norte-A")
	_build_fence_line(Vector3(66.0, 0.0, -30.0), Vector3(72.0, 0.0, -30.0), wood_mat, wire_mat, "Mangueira Norte-B")
	_build_fence_line(Vector3(56.0, 0.0, -18.0), Vector3(56.0, 0.0, -30.0), wood_mat, wire_mat, "Mangueira Oeste")
	_build_fence_line(Vector3(72.0, 0.0, -18.0), Vector3(72.0, 0.0, -30.0), wood_mat, wire_mat, "Mangueira Leste")

	# Two side pastures & perimeter fences
	_build_fence_line(Vector3(-82.0, 0.0, -40.0), Vector3(-54.0, 0.0, -40.0), wood_mat, wire_mat, "Potreiro Oeste Sul")
	_build_fence_line(Vector3(-82.0, 0.0, -96.0), Vector3(-54.0, 0.0, -96.0), wood_mat, wire_mat, "Potreiro Oeste Norte")
	_build_fence_line(Vector3(-82.0, 0.0, -40.0), Vector3(-82.0, 0.0, -96.0), wood_mat, wire_mat, "Potreiro Oeste Lat")
	_build_fence_line(Vector3(54.0, 0.0, -40.0), Vector3(82.0, 0.0, -40.0), wood_mat, wire_mat, "Potreiro Leste Sul")
	_build_fence_line(Vector3(54.0, 0.0, -96.0), Vector3(82.0, 0.0, -96.0), wood_mat, wire_mat, "Potreiro Leste Norte")
	_build_fence_line(Vector3(82.0, 0.0, -40.0), Vector3(82.0, 0.0, -96.0), wood_mat, wire_mat, "Potreiro Leste Lat")

	# Low agrometeorological mast (10 m) clear of plots
	var mast_pos := Vector3(56.0, 0.0, -68.0)
	_cyl(self, 0.35, 10.0, Vector3(mast_pos.x, 5.0, mast_pos.z), steel_mat)
	_box(self, Vector3(1.2, 0.25, 0.3), Vector3(mast_pos.x, 9.8, mast_pos.z), _mat(Color("f59e0b"), 0.0, 0.5, true))
	obstacles.append({
		"name": "Torre Meteorológica (10m)",
		"kind": "tower",
		"type": "cylinder",
		"center": mast_pos,
		"radius": 0.65,
		"height": 10.2,
	})

	# Dynamic Home marker & Windsock
	add_child(home_marker)
	_cyl(home_marker, 0.68, 0.03, Vector3(0.0, 0.05, 0.0), _mat(Color("59d9ef"), 0.0, 0.4, true))
	home_marker.position = Vector3.ZERO

	_cyl(self, 0.05, 2.4, Vector3(4.5, 1.2, -2.0), steel_mat)
	add_child(windsock_pivot)
	windsock_pivot.position = Vector3(4.5, 2.35, -2.0)
	var sock := _box(windsock_pivot, Vector3(0.18, 0.18, 0.8), Vector3(0.0, -0.35, 0.38), _mat(Color("ff6b35"), 0.0, 0.65))
	sock.rotation.x = 0.35

	return {
		"world_id": "FARM",
		"revision": 1,
		"title": "Fazenda Experimental",
		"home_pos": Vector3(0.0, 0.25, 0.0),
		"floor_y": 0.25,
		"bounds_min": Vector3(-200.0, 0.0, -200.0),
		"bounds_max": Vector3(200.0, 80.0, 200.0),
		"obstacles": obstacles,
		"targets": targets,
		"plots": plots,
		"no_land_zones": [],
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
