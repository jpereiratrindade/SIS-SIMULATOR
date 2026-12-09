extends Node
## Poll local SIS-SIMULATOR Academy portal for active mode and training mission.
const URL := "http://127.0.0.1:8796/api/flight-state"
const TELEMETRY_URL := "http://127.0.0.1:8796/api/telemetry"

var online: bool = false
var command_seq: int = -1
var command_id: String = ""
var session_id: String = ""
var contract_version: int = 1
var world_id: String = "LEGACY"
var state: Dictionary = {}
var copilot_seq: int = -1
var copilot_cmd: Dictionary = {}

var _http: HTTPRequest = HTTPRequest.new()
var _tx_http: HTTPRequest = HTTPRequest.new()
var _timer: Timer = Timer.new()
var _tx_accum: float = 0.0

func _ready() -> void:
	if "--smoke-test" in OS.get_cmdline_user_args():
		return
	add_child(_http)
	_http.timeout = 0.3
	_http.request_completed.connect(_received)
	add_child(_tx_http)
	_tx_http.timeout = 0.3
	add_child(_timer)
	_timer.wait_time = 0.4
	_timer.timeout.connect(_poll)
	_timer.start()
	call_deferred("_poll")

func _poll() -> void:
	if _http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		_http.request(URL)

func send_telemetry(dt: float, payload: Dictionary) -> void:
	if "--smoke-test" in OS.get_cmdline_user_args() or not online:
		return
	_tx_accum += dt
	if _tx_accum < 0.2:
		return
	if _tx_http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		_tx_accum = 0.0
		var headers := PackedStringArray(["Content-Type: application/json"])
		_tx_http.request(TELEMETRY_URL, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))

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
