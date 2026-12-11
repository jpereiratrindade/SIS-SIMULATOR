extends RefCounted
## Persistent Hall of Fame (Top 10) and Pilot Profile storage for Flight Lab Game Mode.

const GameAvatars = preload("res://game_avatars.gd")

const MAX_ENTRIES := 10
const DEFAULT_HALL_PATH := "user://game_hall_of_fame.json"
const DEFAULT_PROFILE_PATH := "user://game_profile.json"

const SEED_ENTRIES: Array[Dictionary] = [
	{
		"id": "seed_1",
		"player_name": "FALCON-01",
		"avatar_id": "falcon",
		"avatar_name": "FALCON",
		"world_id": "LEGACY",
		"score": 1120,
		"medal": "OURO",
		"checkpoints": 5,
		"total_cp": 5,
		"photos": 3,
		"collisions": 0,
		"elapsed_s": 68.4,
		"time_left_s": 51.6,
		"outcome": "VICTORY",
		"date": "ARCADE REF",
		"is_seed": true,
	},
	{
		"id": "seed_2",
		"player_name": "VALKYRIE",
		"avatar_id": "valkyrie",
		"avatar_name": "VALKYRIE",
		"world_id": "LEGACY",
		"score": 940,
		"medal": "PRATA",
		"checkpoints": 5,
		"total_cp": 5,
		"photos": 2,
		"collisions": 0,
		"elapsed_s": 82.1,
		"time_left_s": 37.9,
		"outcome": "VICTORY",
		"date": "ARCADE REF",
		"is_seed": true,
	},
	{
		"id": "seed_3",
		"player_name": "NOVA-X",
		"avatar_id": "nova",
		"avatar_name": "NOVA",
		"world_id": "LEGACY",
		"score": 760,
		"medal": "PRATA",
		"checkpoints": 5,
		"total_cp": 5,
		"photos": 1,
		"collisions": 0,
		"elapsed_s": 96.5,
		"time_left_s": 23.5,
		"outcome": "VICTORY",
		"date": "ARCADE REF",
		"is_seed": true,
	},
	{
		"id": "seed_4",
		"player_name": "VECTOR",
		"avatar_id": "vector",
		"avatar_name": "VECTOR",
		"world_id": "LEGACY",
		"score": 580,
		"medal": "BRONZE",
		"checkpoints": 4,
		"total_cp": 5,
		"photos": 1,
		"collisions": 1,
		"elapsed_s": 112.0,
		"time_left_s": 0.0,
		"outcome": "TIMEOUT",
		"date": "ARCADE REF",
		"is_seed": true,
	},
	{
		"id": "seed_5",
		"player_name": "BLAZE",
		"avatar_id": "blaze",
		"avatar_name": "BLAZE",
		"world_id": "LEGACY",
		"score": 410,
		"medal": "BRONZE",
		"checkpoints": 3,
		"total_cp": 5,
		"photos": 0,
		"collisions": 1,
		"elapsed_s": 120.0,
		"time_left_s": 0.0,
		"outcome": "TIMEOUT",
		"date": "ARCADE REF",
		"is_seed": true,
	},
]

var hall_path: String = DEFAULT_HALL_PATH
var profile_path: String = DEFAULT_PROFILE_PATH
var entries: Array[Dictionary] = []
var profile: Dictionary = {}
var revision: int = 0

func configure_paths(h_path: String, p_path: String) -> void:
	hall_path = h_path
	profile_path = p_path

func load_all() -> void:
	load_hall()
	load_profile()

func sanitize_name(raw_name: String, fallback: String = "PILOTO") -> String:
	var cleaned := raw_name.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges()
	var out := ""
	for i in range(cleaned.length()):
		var code := cleaned.unicode_at(i)
		if code >= 32:
			out += cleaned[i]
	out = out.strip_edges()
	if out.length() > 18:
		out = out.substr(0, 18).strip_edges()
	if out.is_empty():
		return fallback
	return out

func _normalize_entry(raw: Dictionary) -> Dictionary:
	var av_id := str(raw.get("avatar_id", "falcon"))
	if not GameAvatars.is_valid_id(av_id):
		av_id = "falcon"
	var av := GameAvatars.get_by_id(av_id)
	var fallback_name := str(av["name"])
	var tot_cp := maxi(1, int(raw.get("total_cp", 5)))
	return {
		"id": str(raw.get("id", "")),
		"player_name": sanitize_name(str(raw.get("player_name", fallback_name)), fallback_name),
		"avatar_id": av_id,
		"avatar_name": str(av["name"]),
		"world_id": str(raw.get("world_id", "LEGACY")),
		"score": maxi(0, int(raw.get("score", 0))),
		"medal": str(raw.get("medal", "CONCLUÍDO")),
		"checkpoints": clampi(int(raw.get("checkpoints", 0)), 0, tot_cp),
		"total_cp": tot_cp,
		"photos": maxi(0, int(raw.get("photos", 0))),
		"collisions": maxi(0, int(raw.get("collisions", 0))),
		"elapsed_s": maxf(0.0, float(raw.get("elapsed_s", 0.0))),
		"time_left_s": maxf(0.0, float(raw.get("time_left_s", 0.0))),
		"outcome": str(raw.get("outcome", "VICTORY")),
		"date": str(raw.get("date", "")),
		"is_seed": bool(raw.get("is_seed", false)),
	}

func _sort_entries() -> void:
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa := int(a.get("score", 0))
		var sb := int(b.get("score", 0))
		if sa != sb:
			return sa > sb
		var ca := int(a.get("checkpoints", 0))
		var cb := int(b.get("checkpoints", 0))
		if ca != cb:
			return ca > cb
		var ea := float(a.get("elapsed_s", 9999.0))
		var eb := float(b.get("elapsed_s", 9999.0))
		if not is_equal_approx(ea, eb):
			return ea < eb
		return not bool(a.get("is_seed", false)) and bool(b.get("is_seed", false))
	)
	if entries.size() > MAX_ENTRIES:
		entries = entries.slice(0, MAX_ENTRIES)

func _build_seed_entries() -> Array[Dictionary]:
	var seeded: Array[Dictionary] = []
	for item in SEED_ENTRIES:
		seeded.append(_normalize_entry(item))
	return seeded

func load_hall() -> Array[Dictionary]:
	entries.clear()
	if FileAccess.file_exists(hall_path):
		var txt := FileAccess.get_file_as_string(hall_path)
		var parsed: Variant = JSON.parse_string(txt)
		var raw_list: Array = []
		if parsed is Dictionary and parsed.get("entries") is Array:
			raw_list = parsed["entries"]
		elif parsed is Array:
			raw_list = parsed
		for item in raw_list:
			if item is Dictionary:
				entries.append(_normalize_entry(item))
	if entries.is_empty():
		entries = _build_seed_entries()
		save_hall()
	else:
		_sort_entries()
	revision += 1
	return entries

func save_hall() -> void:
	var f := FileAccess.open(hall_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"version": 1, "entries": entries}, "\t") + "\n")
		f.close()

func reset_hall() -> Array[Dictionary]:
	entries = _build_seed_entries()
	_sort_entries()
	save_hall()
	revision += 1
	return entries

func load_profile() -> Dictionary:
	var defaults := {
		"avatar_id": "falcon",
		"player_name": "FALCON",
		"time_limit_s": 120.0,
		"wind_profile": "ALEATORIO",
		"gust_mode": 3,
		"world_id": "LEGACY",
		"runs_count": 0,
		"best_score": 0,
		"best_medal": "",
	}
	if FileAccess.file_exists(profile_path):
		var txt := FileAccess.get_file_as_string(profile_path)
		var parsed: Variant = JSON.parse_string(txt)
		if parsed is Dictionary:
			var av_id := str(parsed.get("avatar_id", "falcon"))
			if not GameAvatars.is_valid_id(av_id):
				av_id = "falcon"
			defaults["avatar_id"] = av_id
			defaults["player_name"] = sanitize_name(str(parsed.get("player_name", "FALCON")), "FALCON")
			defaults["time_limit_s"] = clampf(float(parsed.get("time_limit_s", 120.0)), 60.0, 300.0)
			var wp := str(parsed.get("wind_profile", "ALEATORIO")).to_upper()
			if not (wp in ["CALMO", "BRISA", "MODERADO", "FORTE", "ALEATORIO"]):
				wp = "ALEATORIO"
			defaults["wind_profile"] = wp
			defaults["gust_mode"] = clampi(int(parsed.get("gust_mode", 3)), 0, 3)
			var wid := str(parsed.get("world_id", "LEGACY")).to_upper()
			if not (wid in ["LEGACY", "ARENA", "PAMPA", "FARM"]):
				wid = "LEGACY"
			defaults["world_id"] = wid
			defaults["runs_count"] = maxi(0, int(parsed.get("runs_count", 0)))
			defaults["best_score"] = maxi(0, int(parsed.get("best_score", 0)))
			defaults["best_medal"] = str(parsed.get("best_medal", ""))
	profile = defaults
	return profile

func save_profile() -> void:
	var f := FileAccess.open(profile_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(profile, "\t") + "\n")
		f.close()

func set_profile_selection(avatar_id: String, player_name: String, time_limit_s: float) -> void:
	if profile.is_empty():
		load_profile()
	var valid_id := avatar_id if GameAvatars.is_valid_id(avatar_id) else "falcon"
	var av := GameAvatars.get_by_id(valid_id)
	profile["avatar_id"] = valid_id
	profile["player_name"] = sanitize_name(player_name, str(av["name"]))
	profile["time_limit_s"] = clampf(time_limit_s, 60.0, 300.0)
	save_profile()

func set_profile_wind(wind_profile: String, gust_mode: int) -> void:
	if profile.is_empty():
		load_profile()
	var wp := wind_profile.strip_edges().to_upper()
	if not (wp in ["CALMO", "BRISA", "MODERADO", "FORTE", "ALEATORIO"]):
		wp = "ALEATORIO"
	profile["wind_profile"] = wp
	profile["gust_mode"] = clampi(gust_mode, 0, 3)
	save_profile()

func set_profile_world(world_id: String) -> void:
	if profile.is_empty():
		load_profile()
	var wid := world_id.strip_edges().to_upper()
	if not (wid in ["LEGACY", "ARENA", "PAMPA", "FARM"]):
		wid = "LEGACY"
	profile["world_id"] = wid
	save_profile()

func _medal_rank(medal: String) -> int:
	match medal:
		"OURO":
			return 4
		"PRATA":
			return 3
		"BRONZE":
			return 2
		"CONCLUÍDO":
			return 1
		_:
			return 0

func record_run(run_data: Dictionary) -> Dictionary:
	if entries.is_empty():
		load_hall()
	if profile.is_empty():
		load_profile()

	var entry_id := "run_%d_%d" % [Time.get_unix_time_from_system(), randi() % 100000]
	var dt_str := Time.get_datetime_string_from_system(false, true)
	if dt_str.length() >= 16:
		dt_str = dt_str.substr(0, 16).replace("T", " ")

	var payload := run_data.duplicate()
	payload["id"] = entry_id
	payload["date"] = dt_str
	payload["is_seed"] = false
	var normalized := _normalize_entry(payload)

	entries.append(normalized)
	_sort_entries()

	var rank := 0
	for i in range(entries.size()):
		if str(entries[i].get("id", "")) == entry_id:
			rank = i + 1
			break

	var sc := int(normalized["score"])
	profile["runs_count"] = int(profile.get("runs_count", 0)) + 1
	if sc > int(profile.get("best_score", 0)):
		profile["best_score"] = sc
	var med := str(normalized["medal"])
	if _medal_rank(med) > _medal_rank(str(profile.get("best_medal", ""))):
		profile["best_medal"] = med

	save_hall()
	save_profile()
	revision += 1

	return {
		"rank": rank,
		"in_hall": rank > 0 and rank <= MAX_ENTRIES,
		"is_new_record": rank == 1,
		"entry_id": entry_id,
		"entry": normalized,
		"entries": entries.duplicate(true),
	}

func get_entries() -> Array[Dictionary]:
	return entries

func get_best_entry() -> Dictionary:
	if entries.is_empty():
		return {}
	return entries[0]

func get_profile() -> Dictionary:
	if profile.is_empty():
		load_profile()
	return profile
