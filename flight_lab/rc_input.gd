extends Node
## Poll the existing local bridge; a repeated packet is not a fresh sample.
const URL = "http://127.0.0.1:8795/api/state"
const TIMEOUT_MS = 350
var axes := Vector4.ZERO # roll, pitch, vertical, yaw; all signed
var dials := Vector2.ZERO # left_dial (gimbal), right_dial (zoom); signed
var buttons: Array[bool] = [false, false, false, false]
var bridge_online := false
var rc2: Dictionary = {}
var device_info: Dictionary = {}
var last_packet := -1
var last_fresh := -1
var valid := false
var http := HTTPRequest.new()
var timer := Timer.new()

func _ready() -> void:
	add_child(http)
	http.timeout = 0.3
	http.request_completed.connect(_received)
	add_child(timer)
	timer.wait_time = 0.05
	timer.timeout.connect(_poll)
	timer.start()

func _poll() -> void:
	if http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		http.request(URL)

func _received(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		bridge_online = false
		valid = false
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary:
		bridge_online = false
		valid = false
		return

	bridge_online = true
	var rc2_dict = data.get("rc2")
	if rc2_dict is Dictionary:
		rc2 = rc2_dict
	var info_dict = data.get("device_info")
	if info_dict is Dictionary:
		device_info = info_dict

	if data.get("connected") != true or data.get("failsafe") != false or data.get("throttle_half") != false:
		valid = false
		return
	var packet = data.get("packets")
	var channels = data.get("channels")
	if not (packet is int or packet is float) or not channels is Dictionary:
		valid = false
		return
	var values: Array[float] = []
	for key in ["roll", "pitch", "throttle", "yaw", "left_dial", "right_dial"]:
		var channel = channels.get(key)
		if not channel is Dictionary or channel.get("raw") == null:
			valid = false
			return
		var n = channel.get("norm")
		if not (n is float or n is int) or not is_finite(float(n)) or absf(float(n)) > 1.001:
			valid = false
			return
		values.append(clampf(float(n), -1.0, 1.0))

	var btn_list = data.get("buttons")
	if btn_list is Array:
		for i in range(mini(4, btn_list.size())):
			var item = btn_list[i]
			if item is Dictionary:
				buttons[i] = bool(item.get("pressed", false))

	if int(packet) != last_packet:
		last_packet = int(packet)
		last_fresh = Time.get_ticks_msec()
		axes = Vector4(values[0], values[1], values[2], values[3])
		dials = Vector2(values[4], values[5])
	valid = true

func fresh() -> bool:
	return valid and last_fresh >= 0 and Time.get_ticks_msec() - last_fresh <= TIMEOUT_MS
