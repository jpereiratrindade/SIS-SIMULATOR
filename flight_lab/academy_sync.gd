extends Node
## Poll local SIS-SIMULATOR Academy portal, report session ACKs and idempotent flight results.
const URL := "http://127.0.0.1:8796/api/flight-state"
const TELEMETRY_URL := "http://127.0.0.1:8796/api/telemetry"
const ACK_URL := "http://127.0.0.1:8796/api/flight-ack"
const RESULT_URL := "http://127.0.0.1:8796/api/flight-result"

var online: bool = false
var command_seq: int = -1
var command_id: String = ""
var session_id: String = ""
var contract_version: int = 1
var world_id: String = "LEGACY"
var state: Dictionary = {}
var copilot_seq: int = -1
var copilot_cmd: Dictionary = {}
var last_ack_payload: Dictionary = {}
var last_result_payload: Dictionary = {}

var _http: HTTPRequest
var _tx_http: HTTPRequest
var _ack_http: HTTPRequest
var _res_http: HTTPRequest
var _timer: Timer
var _tx_accum: float = 0.0
var _service_token: String = ""

func _ready() -> void:
	_load_service_token()
	if "--smoke-test" in OS.get_cmdline_user_args():
		return
	_http = HTTPRequest.new()
	add_child(_http)
	_http.timeout = 0.3
	_http.request_completed.connect(_received)
	_tx_http = HTTPRequest.new()
	add_child(_tx_http)
	_tx_http.timeout = 0.3
	_ack_http = HTTPRequest.new()
	add_child(_ack_http)
	_ack_http.timeout = 0.5
	_res_http = HTTPRequest.new()
	add_child(_res_http)
	_res_http.timeout = 1.0
	_timer = Timer.new()
	add_child(_timer)
	_timer.wait_time = 0.4
	_timer.timeout.connect(_poll)
	_timer.start()
	call_deferred("_poll")

func _load_service_token() -> void:
	var env_tok: String = OS.get_environment("SIS_ACADEMY_SERVICE_TOKEN").strip_edges()
	if not env_tok.is_empty():
		_service_token = env_tok
		return
	var xdg: String = OS.get_environment("XDG_DATA_HOME").strip_edges()
	var base: String = xdg if not xdg.is_empty() else OS.get_environment("HOME").path_join(".local/share")
	var tok_path: String = base.path_join("sis-simulator/academy/academy.service_token")
	if FileAccess.file_exists(tok_path):
		_service_token = FileAccess.get_file_as_string(tok_path).strip_edges()

func _poll() -> void:
	if _http != null and _http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		_http.request(URL)

func send_telemetry(dt: float, payload: Dictionary) -> void:
	if "--smoke-test" in OS.get_cmdline_user_args() or not online or _tx_http == null:
		return
	_tx_accum += dt
	if _tx_accum < 0.2:
		return
	if _tx_http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		_tx_accum = 0.0
		var headers := PackedStringArray(["Content-Type: application/json"])
		_tx_http.request(TELEMETRY_URL, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))

func send_ack(sess_id: String, cmd_id: String, ack_state: String, detail: String = "") -> void:
	if sess_id.is_empty():
		return
	var payload := {
		"session_id": sess_id,
		"command_id": cmd_id,
		"ack_state": ack_state,
		"detail": detail,
	}
	last_ack_payload = payload
	if "--smoke-test" in OS.get_cmdline_user_args() or not online or _ack_http == null:
		return
	if _service_token.is_empty():
		_load_service_token()
	if _service_token.is_empty():
		return
	if _ack_http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		var headers := PackedStringArray([
			"Content-Type: application/json",
			"X-SIS-Service-Token: " + _service_token,
		])
		_ack_http.request(ACK_URL, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))

func send_result(payload: Dictionary) -> void:
	var sess_id: String = str(payload.get("session_id", ""))
	if sess_id.is_empty():
		return
	last_result_payload = payload.duplicate(true)
	if "--smoke-test" in OS.get_cmdline_user_args() or not online or _res_http == null:
		return
	if _service_token.is_empty():
		_load_service_token()
	if _service_token.is_empty():
		return
	if _res_http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		var headers := PackedStringArray([
			"Content-Type: application/json",
			"X-SIS-Service-Token: " + _service_token,
		])
		_res_http.request(RESULT_URL, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))

func _received(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		online = false
		return
	var data: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary or str(data.get("status", "")) != "ok":
		online = false
		return
	online = true
	state = data
	command_seq = int(data.get("command_seq", 0))
	command_id = str(data.get("command_id", ""))
	session_id = str(data.get("session_id", ""))
	contract_version = int(data.get("contract_version", 1))
	world_id = str(data.get("world_id", "LEGACY"))
	var cp: Variant = data.get("copilot")
	if cp is Dictionary:
		copilot_cmd = cp
		copilot_seq = int(cp.get("seq", 0))
