extends Node3D
## Procedural original visuals; all environment geometry is decorative.
var rotors: Array[Node3D] = []
var gimbal_pivot := Node3D.new()

func material(color: Color, metallic: float = 0.0, roughness: float = 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m

func mesh_node(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	parent.add_child(n)
	n.position = pos
	return n

func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return mesh_node(parent, m, pos, mat)

func cylinder(parent: Node3D, r: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = height
	return mesh_node(parent, m, pos, mat)

func ellipsoid(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 16
	m.rings = 8
	var n := mesh_node(parent, m, pos, mat)
	n.scale = size
	return n

func build_environment(env: Environment, sun: DirectionalLight3D, ground: MeshInstance3D, pad: Node3D) -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("3278ac")
	sky_material.sky_horizon_color = Color("b7d5e4")
	sky_material.ground_bottom_color = Color("62744e")
	sky_material.ground_horizon_color = Color("bac6ad")
	var sky := Sky.new()
	sky.sky_material = sky_material
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_energy = 0.65
	sun.light_color = Color("fff0d7")
	sun.light_energy = 1.15
	sun.directional_shadow_max_distance = 100.0
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode cull_back;
varying vec3 world_position;
void vertex() { world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise2(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f); return mix(mix(hash2(i),hash2(i+vec2(1.0,0.0)),f.x),mix(hash2(i+vec2(0.0,1.0)),hash2(i+vec2(1.0,1.0)),f.x),f.y); }
void fragment() {
 vec2 p = world_position.xz;
 float n = noise2(p*0.12)*0.65 + noise2(p*2.3)*0.25 + noise2(p*18.0)*0.1;
 vec3 grass = mix(vec3(0.18,0.27,0.10),vec3(0.42,0.49,0.22),n);
 float trail = 1.0-smoothstep(1.4,2.2,abs(p.x-14.0-sin(p.y*0.045)*3.0));
 ALBEDO = mix(grass, mix(vec3(0.35,0.26,0.15),vec3(0.52,0.42,0.27),n), trail*0.88);
 ROUGHNESS = 0.96;
}
"""
	var terrain := ShaderMaterial.new()
	terrain.shader = shader
	ground.material_override = terrain
	# Pad retains its original position and size. Replace only its decorative cross.
	for child in pad.get_children():
		if child is MeshInstance3D:
			child.hide()
	var dark := material(Color("26343c"))
	var gold := material(Color("e8b84f"))
	var white := material(Color("f1f3ea"))
	cylinder(pad, 1.42, 0.025, Vector3(0, 0.03, 0), gold)
	cylinder(pad, 1.32, 0.027, Vector3(0, 0.045, 0), dark)
	for x in [-0.33, 0.33]:
		box(pad, Vector3(0.16, 0.018, 1.2), Vector3(x, 0.069, 0), white)
	box(pad, Vector3(0.65, 0.018, 0.16), Vector3(0, 0.069, 0), white)
	var wood := material(Color("746047"))
	var wire := material(Color("52605f"), 0.3)
	for i in range(20):
		var z := -12.0 - i * 4.0
		box(self, Vector3(0.11, 1.2, 0.11), Vector3(-18, 0.6, z), wood)
		if i < 19:
			for y in [0.40, 0.78, 1.08]:
				box(self, Vector3(0.022, 0.022, 4.0), Vector3(-18, y, z - 2), wire)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4217
	var leaf := material(Color("405b30"))
	var leaf_light := material(Color("627944"))
	for i in range(24):
		var x := rng.randf_range(24, 100) * (-1.0 if i % 2 == 0 else 1.0)
		var z := rng.randf_range(-135, -30)
		var height := rng.randf_range(2.0, 4.2)
		cylinder(self, 0.13, height, Vector3(x, height / 2, z), wood)
		ellipsoid(self, Vector3(x, height, z), Vector3(3, 2.7, 3), leaf)
		ellipsoid(self, Vector3(x + 0.7, height + 0.5, z), Vector3(2.1, 2.0, 2.4), leaf_light)

func build_drone(body: Node3D) -> void:
	var shell := material(Color("c5cbd0"), 0.16, 0.42)
	var trim := material(Color("46515a"), 0.12, 0.55)
	var blade := material(Color("253038"), 0.1, 0.6)
	var lens := material(Color("122c43"), 0.65, 0.14)
	ellipsoid(body, Vector3(0, 0.015, 0), Vector3(0.245, 0.13, 0.39), shell)
	ellipsoid(body, Vector3(0, -0.043, 0.015), Vector3(0.205, 0.075, 0.32), trim)
	gimbal_pivot.name = "GimbalPivot"
	body.add_child(gimbal_pivot)
	gimbal_pivot.position = Vector3(0, -0.045, -0.19)
	box(gimbal_pivot, Vector3(0.11, 0.08, 0.07), Vector3.ZERO, trim)
	var glass := cylinder(gimbal_pivot, 0.029, 0.018, Vector3(0, 0, -0.045), lens)
	glass.rotation.x = PI / 2.0
	for x in [-1, 1]:
		for z in [-1, 1]:
			var arm := box(body, Vector3(0.31, 0.046, 0.060), Vector3(x * 0.12, 0, z * 0.12), shell)
			arm.rotation.y = -x * z * PI / 4.0
			var p := Vector3(x * 0.24, 0.036, z * 0.24)
			cylinder(body, 0.052, 0.07, p, trim)
			var pivot := Node3D.new()
			body.add_child(pivot)
			pivot.position = p + Vector3(0, 0.045, 0)
			rotors.append(pivot)
			cylinder(pivot, 0.029, 0.019, Vector3.ZERO, trim)
			for sign_value in [-1, 1]:
				var prop := ellipsoid(pivot, Vector3(sign_value * 0.065, 0, 0), Vector3(0.115, 0.008, 0.025), blade)
				prop.rotation.y = sign_value * 0.10
			var led := material(Color("e64a4a") if z < 0 else Color("61dba5"))
			led.emission_enabled = true
			led.emission = led.albedo_color
			box(body, Vector3(0.028, 0.015, 0.028), p + Vector3(0, -0.045, 0), led)

func set_gimbal_pitch(deg: float) -> void:
	gimbal_pivot.rotation_degrees.x = clampf(deg, -90.0, 30.0)

func animate_rotors(dt: float, active: bool) -> void:
	if not active:
		return
	for i in range(rotors.size()):
		rotors[i].rotate_y(dt * 57.0 * (1.0 if i % 2 == 0 else -1.0))
