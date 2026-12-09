extends Node3D
## Adapter wrapping visual_world.gd as the LEGACY playable world without altering visual_world.gd.
const VisualWorld = preload("res://visual_world.gd")

var _visuals: VisualWorld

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

func build_world(env: Environment, sun: DirectionalLight3D) -> Dictionary:
	_visuals = VisualWorld.new()
	add_child(_visuals)
	var ground := _box(self, Vector3(400, 0.15, 400), Vector3(0, -0.075, 0), Color("68834e"))
	var pad := _box(self, Vector3(3, 0.03, 3), Vector3(0, 0.015, 0), Color("66717b"))
	pad.name = "HomePad"
	_box(pad, Vector3(0.15, 0.03, 2), Vector3(0, 0.03, 0), Color.WHITE)
	_box(pad, Vector3(2, 0.03, 0.15), Vector3(0, 0.03, 0), Color.WHITE)
	for i in range(1, 7):
		_box(self, Vector3(0.4, 1.5, 0.4), Vector3(-12, 0.75, -i * 10), Color("d8c496"))
	_visuals.build_environment(env, sun, ground, pad)
	return {
		"world_id": "LEGACY",
		"revision": 1,
		"title": "Campo experimental",
		"home_pos": Vector3(0.0, 0.25, 0.0),
		"floor_y": 0.25,
		"bounds_min": Vector3(-200.0, 0.0, -200.0),
		"bounds_max": Vector3(200.0, 120.0, 200.0),
		"obstacles": _visuals.obstacles,
		"targets": [],
	}

func set_home_marker(pos: Vector3) -> void:
	if is_instance_valid(_visuals):
		_visuals.set_home_marker(pos)

func update_windsock(wind_vec: Vector3) -> void:
	if is_instance_valid(_visuals):
		_visuals.update_windsock(wind_vec)
