extends Node
## Dedicated HUD-free onboard SubViewport camera for realistic drone photo capture,
## ground footprint / GSD estimation, and SHA-256 media integrity metadata.

const IMG_WIDTH := 1280
const IMG_HEIGHT := 720

var viewport: SubViewport = SubViewport.new()
var cam: Camera3D = Camera3D.new()

func _ready() -> void:
	viewport.name = "OnboardViewport"
	viewport.size = Vector2i(IMG_WIDTH, IMG_HEIGHT)
	viewport.own_world_3d = false
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.transparent_bg = false
	add_child(viewport)

	cam.name = "OnboardCamera3D"
	cam.current = true
	cam.far = 1200.0
	cam.fov = 80.0
	viewport.add_child(cam)

func sync_pose(drone_pos: Vector3, heading: float, gimbal_deg: float, zoom_factor: float) -> void:
	cam.fov = clampf(80.0 / maxf(zoom_factor, 1.0), 16.0, 80.0)
	cam.position = drone_pos + Vector3(0.0, -0.045, -0.26).rotated(Vector3.UP, heading)
	cam.rotation = Vector3(deg_to_rad(gimbal_deg), heading, 0.0)

func estimate_ground_footprint(alt_m: float, gimbal_deg: float, fov_deg: float, drone_pos: Vector3, _heading: float, plots: Array[Dictionary]) -> Dictionary:
	if gimbal_deg <= -75.0 and alt_m > 0.5:
		var fov_v: float = deg_to_rad(clampf(fov_deg, 10.0, 120.0))
		var aspect: float = float(IMG_WIDTH) / float(IMG_HEIGHT)
		var fov_h: float = 2.0 * atan(tan(fov_v * 0.5) * aspect)
		var width_m: float = 2.0 * alt_m * tan(fov_h * 0.5)
		var height_m: float = 2.0 * alt_m * tan(fov_v * 0.5)
		var gsd_cm_px: float = (width_m * 100.0) / float(IMG_WIDTH)
		var half_span: float = maxf(width_m, height_m) * 0.5
		var covered: Array[String] = []
		for p in plots:
			if not (p is Dictionary):
				continue
			var pid: String = str(p.get("id", ""))
			var p_center: Vector3 = p.get("center", Vector3.ZERO)
			var p_size: Vector2 = p.get("size", Vector2(20.0, 20.0))
			if pid.is_empty():
				continue
			var overlap_x: bool = absf(drone_pos.x - p_center.x) <= (half_span + p_size.x * 0.5)
			var overlap_z: bool = absf(drone_pos.z - p_center.z) <= (half_span + p_size.y * 0.5)
			if overlap_x and overlap_z:
				covered.append(pid)
		return {
			"nadir_mode": true,
			"footprint_width_m": snappedf(width_m, 0.01),
			"footprint_height_m": snappedf(height_m, 0.01),
			"gsd_cm_px": snappedf(gsd_cm_px, 0.01),
			"covered_plots": covered,
			"provenance": "simulated_nadir_not_orthomosaic",
		}
	return {
		"nadir_mode": false,
		"footprint_width_m": 0.0,
		"footprint_height_m": 0.0,
		"gsd_cm_px": 0.0,
		"covered_plots": [],
		"provenance": "simulated_oblique",
	}

func compute_file_sha256(file_path: String) -> String:
	if not FileAccess.file_exists(file_path):
		return ""
	return FileAccess.get_sha256(file_path)

func _write_json(file_path: String, meta: Dictionary) -> void:
	var f := FileAccess.open(file_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(meta, "\t") + "\n")
		f.close()

func capture_to_disk(base_path: String, meta: Dictionary, dry_run: bool = false) -> Dictionary:
	var out: Dictionary = meta.duplicate(true)
	out["camera_source"] = "onboard_subviewport_no_hud"
	out["fov_deg"] = snappedf(cam.fov, 0.1)
	out["image_width"] = IMG_WIDTH
	out["image_height"] = IMG_HEIGHT
	out["timestamp_utc"] = Time.get_datetime_string_from_system(true, true) + "Z"
	if dry_run or DisplayServer.get_name() == "headless":
		return out

	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var tex := viewport.get_texture()
	if tex != null:
		var img := tex.get_image()
		if img != null:
			var png_path := base_path + ".png"
			if img.save_png(png_path) == OK:
				out["image_file"] = png_path.get_file()
				out["sha256"] = compute_file_sha256(png_path)
	_write_json(base_path + ".json", out)
	return out
