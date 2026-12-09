extends Node3D
## World lifecycle manager: validates catalog allowlist, swaps WorldRoot cleanly, preserves --scene precedence.

const CATALOG_WORLDS_PATH := "res://catalog/worlds.json"
const WORLD_SCRIPTS := {
	"LEGACY": "res://worlds/legacy/world.gd",
	"ARENA": "res://worlds/arena/world.gd",
	"PAMPA": "res://worlds/pampa/world.gd",
	"FARM": "res://worlds/farm/world.gd",
}

var world_root: Node3D = Node3D.new()
var current_world_id: String = ""
var current_revision: int = 1
var current_title: String = ""
var current_world_node: Node3D = null
var custom_scene_locked: bool = false
var custom_scene_name: String = ""

var _env: Environment
var _sun: DirectionalLight3D
var _catalog_by_id: Dictionary = {}

func _ready() -> void:
	world_root.name = "WorldRoot"
	add_child(world_root)
	_load_catalog()

func _load_catalog() -> void:
	_catalog_by_id = {}
	if not FileAccess.file_exists(CATALOG_WORLDS_PATH):
		return
	var raw := FileAccess.get_file_as_string(CATALOG_WORLDS_PATH)
	var parsed: Variant = JSON.parse_string(raw)
	if not parsed is Dictionary:
		return
	var list: Variant = parsed.get("worlds", [])
	if not list is Array:
		return
	for item in list:
		if item is Dictionary and item.has("world_id"):
			_catalog_by_id[str(item["world_id"])] = item

func configure(env: Environment, sun: DirectionalLight3D) -> void:
	_env = env
	_sun = sun

func _is_playable(world_id: String) -> bool:
	if not WORLD_SCRIPTS.has(world_id):
		return false
	if _catalog_by_id.has(world_id):
		var st := str(_catalog_by_id[world_id].get("status", ""))
		return st == "ready" or st == "experimental"
	return true

func _clear_world_root() -> void:
	for child in world_root.get_children():
		world_root.remove_child(child)
		if is_instance_valid(child) and not child.is_queued_for_deletion():
			child.free()
	current_world_node = null

func load_world(world_id: String) -> Dictionary:
	if custom_scene_locked:
		return {"ok": false, "locked": true, "error": "Cena --scene ativa: troca remota bloqueada."}
	var wid := world_id.strip_edges()
	if not _is_playable(wid):
		return {"ok": false, "error": "Mundo indisponível ou não homologado: " + wid}
	var script_path: String = WORLD_SCRIPTS[wid]
	var res: Variant = load(script_path)
	if res == null or not res is Script:
		return {"ok": false, "error": "Falha ao carregar recurso do mundo: " + wid}
	var next_node: Variant = (res as Script).new()
	if next_node == null or not next_node is Node3D or not next_node.has_method("build_world"):
		if next_node is Object:
			next_node.free()
		return {"ok": false, "error": "Implementação inválida para o mundo: " + wid}

	_clear_world_root()
	current_world_node = next_node as Node3D
	current_world_node.name = "World_" + wid
	world_root.add_child(current_world_node)
	var meta: Dictionary = current_world_node.call("build_world", _env, _sun)
	current_world_id = str(meta.get("world_id", wid))
	current_revision = int(meta.get("revision", 1))
	current_title = str(meta.get("title", wid))
	meta["ok"] = true
	return meta

func lock_custom_scene(imported: Node3D, label_text: String) -> void:
	_clear_world_root()
	custom_scene_locked = true
	custom_scene_name = label_text
	current_world_id = "CUSTOM_SCENE"
	current_title = label_text
	current_world_node = imported
	world_root.add_child(imported)

func get_world_child_count() -> int:
	return world_root.get_child_count()

func set_home_marker(pos: Vector3) -> void:
	if is_instance_valid(current_world_node) and current_world_node.has_method("set_home_marker"):
		current_world_node.call("set_home_marker", pos)

func update_windsock(wind_vec: Vector3) -> void:
	if is_instance_valid(current_world_node) and current_world_node.has_method("update_windsock"):
		current_world_node.call("update_windsock", wind_vec)
