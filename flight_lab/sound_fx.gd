extends Node
## Procedural 16-bit PCM WAV synthesizer for Flight Lab (no external audio assets).

const MIX_RATE := 22050

var muted: bool = false

var _headless: bool = false
var _rotor_player: AudioStreamPlayer
var _fx_player: AudioStreamPlayer
var _warn_player: AudioStreamPlayer
var _fx_streams: Dictionary = {}
var _alert_timer: float = 0.0

func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	_build_streams()
	if _headless:
		return
	_rotor_player = AudioStreamPlayer.new()
	_rotor_player.stream = _fx_streams["rotor_loop"]
	_rotor_player.volume_db = -18.0
	add_child(_rotor_player)

	_fx_player = AudioStreamPlayer.new()
	_fx_player.volume_db = -8.0
	add_child(_fx_player)

	_warn_player = AudioStreamPlayer.new()
	_warn_player.volume_db = -10.0
	add_child(_warn_player)

func _pack_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var s := clampf(samples[i], -1.0, 1.0)
		var v := clampi(int(round(s * 32767.0)), -32768, 32767)
		if v < 0:
			v += 65536
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav

func _make_rotor_loop() -> AudioStreamWAV:
	var n := MIX_RATE
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		# Integer-Hz harmonics for seamless 1.0s loop
		var hum := 0.24 * sin(TAU * 96.0 * t) + 0.16 * sin(TAU * 192.0 * t) + 0.09 * sin(TAU * 288.0 * t)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.14)
		buf[i] = (hum + lp * 0.18) * 0.65
	return _pack_wav(buf, true)

func _make_tones(notes: Array, wave: String = "sine", amp: float = 0.45) -> AudioStreamWAV:
	var total_dur := 0.0
	for item in notes:
		total_dur += float(item[1])
	var n := maxi(1, int(total_dur * MIX_RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var cursor := 0
	for item in notes:
		var freq := float(item[0])
		var dur := float(item[1])
		var count := int(dur * MIX_RATE)
		for j in range(count):
			var idx := cursor + j
			if idx >= n:
				break
			var t := float(j) / float(MIX_RATE)
			var u := float(j) / float(maxi(1, count))
			var env := sin(minf(u / 0.12, 1.0) * PI * 0.5) * pow(maxf(0.0, 1.0 - u), 0.6)
			var sig := 0.0
			if freq > 0.0:
				var ph := TAU * freq * t
				if wave == "tri":
					sig = (2.0 / PI) * asin(sin(ph))
				elif wave == "sq":
					sig = 0.6 if sin(ph) >= 0.0 else -0.6
				else:
					sig = sin(ph)
			buf[idx] = sig * env * amp
		cursor += count
	return _pack_wav(buf, false)

func _make_shutter() -> AudioStreamWAV:
	var n := int(0.09 * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for i in range(n):
		var u := float(i) / float(n)
		var env := exp(-u * 26.0) + (0.6 * exp(-pow((u - 0.35) * 18.0, 2.0)))
		var click := sin(TAU * 1900.0 * float(i) / float(MIX_RATE)) * 0.45
		buf[i] = (rng.randf_range(-0.6, 0.6) + click) * env * 0.55
	return _pack_wav(buf, false)

func _make_collision() -> AudioStreamWAV:
	var n := int(0.28 * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	for i in range(n):
		var t := float(i) / float(MIX_RATE)
		var u := float(i) / float(n)
		var thud := sin(TAU * lerpf(135.0, 48.0, u) * t)
		var grit := rng.randf_range(-0.5, 0.5) * exp(-u * 9.0)
		buf[i] = (thud * 0.65 + grit) * exp(-u * 6.5) * 0.75
	return _pack_wav(buf, false)

func _build_streams() -> void:
	_fx_streams["rotor_loop"] = _make_rotor_loop()
	_fx_streams["arm"] = _make_tones([[523.0, 0.07], [659.0, 0.07], [784.0, 0.12]], "tri", 0.45)
	_fx_streams["disarm"] = _make_tones([[659.0, 0.08], [440.0, 0.13]], "tri", 0.40)
	_fx_streams["photo"] = _make_shutter()
	_fx_streams["rec_start"] = _make_tones([[880.0, 0.06], [1174.0, 0.10]], "sine", 0.42)
	_fx_streams["rec_stop"] = _make_tones([[987.0, 0.06], [659.0, 0.11]], "sine", 0.40)
	_fx_streams["checkpoint"] = _make_tones([[784.0, 0.07], [1046.0, 0.12], [1318.0, 0.14]], "tri", 0.50)
	_fx_streams["medal"] = _make_tones([[523.0, 0.09], [659.0, 0.09], [784.0, 0.09], [1046.0, 0.24]], "tri", 0.52)
	_fx_streams["collision"] = _make_collision()
	_fx_streams["copilot_radio"] = _make_tones([[1046.0, 0.06], [0.0, 0.03], [1318.0, 0.09]], "sine", 0.48)
	_fx_streams["rth_beep"] = _make_tones([[880.0, 0.10]], "sine", 0.30)
	_fx_streams["warn_beep"] = _make_tones([[1100.0, 0.08], [760.0, 0.10]], "sq", 0.28)
	_fx_streams["ui_select"] = _make_tones([[660.0, 0.035], [880.0, 0.045]], "tri", 0.30)
	_fx_streams["game_start"] = _make_tones([[523.0, 0.065], [659.0, 0.065], [784.0, 0.065], [1046.0, 0.16]], "tri", 0.48)
	_fx_streams["countdown_tick"] = _make_tones([[988.0, 0.045]], "sq", 0.24)
	_fx_streams["new_record"] = _make_tones([[523.0, 0.07], [659.0, 0.07], [784.0, 0.07], [1046.0, 0.08], [1318.0, 0.09], [1568.0, 0.24]], "tri", 0.52)
	_fx_streams["timeout"] = _make_tones([[440.0, 0.10], [370.0, 0.10], [311.0, 0.11], [261.0, 0.22]], "tri", 0.42)

func toggle_mute() -> bool:
	muted = not muted
	if muted and not _headless:
		if _rotor_player != null and _rotor_player.playing:
			_rotor_player.stop()
		if _warn_player != null and _warn_player.playing:
			_warn_player.stop()
	return muted

func play_event(ev_name: String) -> void:
	if muted or _headless or _fx_player == null:
		return
	var stream: AudioStreamWAV = _fx_streams.get(ev_name)
	if stream == null:
		return
	_fx_player.stream = stream
	_fx_player.play()

func update_flight(active: bool, airborne: bool, speed_ms: float, wind_ms: float, mode_idx: int) -> void:
	if _headless or _rotor_player == null:
		return
	if muted or not active:
		if _rotor_player.playing:
			_rotor_player.stop()
		return
	if not _rotor_player.playing:
		_rotor_player.play()
	var base_pitch := 0.78 if not airborne else 1.00
	var dyn_pitch := clampf(speed_ms * 0.035 + wind_ms * 0.012 + float(mode_idx) * 0.07, 0.0, 0.65)
	_rotor_player.pitch_scale = lerpf(_rotor_player.pitch_scale, base_pitch + dyn_pitch, 0.18)
	var target_db := -18.5 if not airborne else clampf(-13.5 + speed_ms * 0.35, -13.5, -7.5)
	_rotor_player.volume_db = lerpf(_rotor_player.volume_db, target_db, 0.15)

func update_alerts(dt: float, rth_active: bool, smart_rth: bool, critical_warn: bool) -> void:
	if muted or _headless or _warn_player == null:
		return
	if not (rth_active or smart_rth or critical_warn):
		_alert_timer = 0.0
		return
	_alert_timer -= dt
	if _alert_timer <= 0.0:
		var stream_key := "warn_beep" if (critical_warn or smart_rth) else "rth_beep"
		_warn_player.stream = _fx_streams[stream_key]
		_warn_player.play()
		_alert_timer = 0.85 if (critical_warn or smart_rth) else 1.25
