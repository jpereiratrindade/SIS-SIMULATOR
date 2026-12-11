extends Node
## Lightweight HTTP multiplayer client for N-player rooms, join codes, peer poses/trails, and per-player Co-Pilot commands.

signal room_joined(room_code: String, player_id: String, world_id: String, is_host: bool)
signal room_left()
signal room_error(message: String)
signal peers_updated(peers: Array)
signal copilot_received(cmd: Dictionary)

var server_url: String = "http://127.0.0.1:8796"
var room_code: String = ""
var player_id: String = ""
var player_color: String = "#38bdf8"
var is_host: bool = false
var in_room: bool = false
var peers: Array[Dictionary] = []
var status_text: String = "SOLO"

var _room_http: HTTPRequest
var _tx_http: HTTPRequest
var _leave_http: HTTPRequest
var _pending_op: String = ""
var _tx_accum: float = 0.0
var _last_cmd_seq: int = 0
var _is_smoke: bool = false

func _ready() -> void:
	_is_smoke = "--smoke-test" in OS.get_cmdline_user_args()
	var env_url: String = OS.get_environment("SIS_SERVER_URL").strip_edges()
	if not env_url.is_empty():
		server_url = normalize_url(env_url)
	if _is_smoke:
		return
	_room_http = HTTPRequest.new()
	add_child(_room_http)
	_room_http.timeout = 2.0
	_room_http.request_completed.connect(_on_room_response)

	_tx_http = HTTPRequest.new()
	add_child(_tx_http)
	_tx_http.timeout = 0.5
	_tx_http.request_completed.connect(_on_tx_response)

	_leave_http = HTTPRequest.new()
	add_child(_leave_http)
	_leave_http.timeout = 1.0

func normalize_url(raw_url: String) -> String:
	var u: String = raw_url.strip_edges()
	if u.is_empty():
		return "http://127.0.0.1:8796"
	if not u.begins_with("http://") and not u.begins_with("https://"):
		u = "http://" + u
	while u.ends_with("/"):
		u = u.substr(0, u.length() - 1)
	return u

func _ensure_player_id() -> String:
	if player_id.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		player_id = "p_%d_%04x" % [Time.get_unix_time_from_system(), rng.randi() & 0xFFFF]
	return player_id

func create_room(url: String, player_name: String, avatar_id: String, world_id: String) -> void:
	server_url = normalize_url(url)
	if _is_smoke or _room_http == null:
		return
	if _room_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_pending_op = "create"
	status_text = "CRIANDO SALA..."
	var payload := {
		"player_id": _ensure_player_id(),
		"player_name": player_name,
		"avatar_id": avatar_id,
		"world_id": world_id,
	}
	var headers := PackedStringArray(["Content-Type: application/json"])
	_room_http.request(server_url + "/api/rooms/create", headers, HTTPClient.METHOD_POST, JSON.stringify(payload))

func join_room(url: String, code: String, player_name: String, avatar_id: String) -> void:
	server_url = normalize_url(url)
	var clean_code: String = code.strip_edges().to_upper()
	if clean_code.is_empty():
		status_text = "INFORME O CÓDIGO DA SALA"
		room_error.emit(status_text)
		return
	if _is_smoke or _room_http == null:
		return
	if _room_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_pending_op = "join"
	status_text = "ENTRANDO EM %s..." % clean_code
	var payload := {
		"room_code": clean_code,
		"player_id": _ensure_player_id(),
		"player_name": player_name,
		"avatar_id": avatar_id,
	}
	var headers := PackedStringArray(["Content-Type: application/json"])
	_room_http.request(server_url + "/api/rooms/join", headers, HTTPClient.METHOD_POST, JSON.stringify(payload))

func leave_room() -> void:
	var old_code := room_code
	var old_pid := player_id
	in_room = false
	room_code = ""
	is_host = false
	peers.clear()
	_last_cmd_seq = 0
	status_text = "SOLO"
	if not _is_smoke and _leave_http != null and not old_code.is_empty() and _leave_http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		var headers := PackedStringArray(["Content-Type: application/json"])
		_leave_http.request(
			server_url + "/api/rooms/leave",
			headers,
			HTTPClient.METHOD_POST,
			JSON.stringify({"room_code": old_code, "player_id": old_pid})
		)
	room_left.emit()

func _on_room_response(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var op := _pending_op
	_pending_op = ""
	if result != HTTPRequest.RESULT_SUCCESS or code < 200 or code >= 300:
		var err_msg := "Falha ao conectar (%d)" % code
		var parsed_err: Variant = JSON.parse_string(body.get_string_from_utf8())
		if parsed_err is Dictionary and parsed_err.has("error"):
			err_msg = str(parsed_err["error"])
		status_text = err_msg
		room_error.emit(err_msg)
		return
	var data: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (data is Dictionary) or str(data.get("status", "")) != "ok":
		status_text = "Resposta inválida da sala"
		room_error.emit(status_text)
		return
	room_code = str(data.get("room_code", "")).strip_edges().to_upper()
	var assigned_pid := str(data.get("player_id", "")).strip_edges()
	if not assigned_pid.is_empty():
		player_id = assigned_pid
	player_color = str(data.get("color", "#38bdf8"))
	var wid := str(data.get("world_id", "LEGACY"))
	is_host = (op == "create")
	in_room = not room_code.is_empty()
	peers.clear()
	_last_cmd_seq = 0
	status_text = "SALA %s • 1 PILOTO" % room_code
	room_joined.emit(room_code, player_id, wid, is_host)

func sync_telemetry(dt: float, payload: Dictionary) -> void:
	if _is_smoke or not in_room or room_code.is_empty() or _tx_http == null:
		return
	_tx_accum += dt
	if _tx_accum < 0.10:
		return
	if _tx_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_tx_accum = 0.0
	var out := payload.duplicate(true)
	out["room_code"] = room_code
	out["player_id"] = _ensure_player_id()
	var headers := PackedStringArray(["Content-Type: application/json"])
	_tx_http.request(server_url + "/api/rooms/telemetry", headers, HTTPClient.METHOD_POST, JSON.stringify(out))

func _on_tx_response(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var data: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (data is Dictionary):
		return
	var raw_peers: Variant = data.get("peers", [])
	var next_peers: Array[Dictionary] = []
	if raw_peers is Array:
		for item in raw_peers:
			if item is Dictionary:
				next_peers.append(item)
	peers = next_peers
	status_text = "SALA %s • %d PILOTO(S)" % [room_code, peers.size() + 1]
	peers_updated.emit(peers)

	var cp: Variant = data.get("copilot")
	if cp is Dictionary:
		var seq_now := int(cp.get("seq", 0))
		if seq_now > _last_cmd_seq:
			_last_cmd_seq = seq_now
			copilot_received.emit(cp)

func get_snapshot() -> Dictionary:
	return {
		"in_room": in_room,
		"room_code": room_code,
		"player_id": player_id,
		"player_color": player_color,
		"is_host": is_host,
		"server_url": server_url,
		"peer_count": peers.size(),
		"status_text": status_text,
	}
