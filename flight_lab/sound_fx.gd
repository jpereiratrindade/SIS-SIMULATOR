extends Node
## Multi-layer procedural quadcopter audio & HDMI output manager (no external assets).

const MIX_RATE := 44100

var muted: bool = false
var output_device_label: String = "PADRÃO"

var _headless: bool = false
var _rotor_player: AudioStreamPlayer
var _wash_player: AudioStreamPlayer
var _fx_player: AudioStreamPlayer
var _warn_player: AudioStreamPlayer
var _fx_streams: Dictionary = {}
var _alert_timer: float = 0.0
var _spool: float = 0.0

func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	_build_streams()
	if _headless:
		return

	_rotor_player = AudioStreamPlayer.new()
	_rotor_player.stream = _fx_streams["rotor_loop"]
	_rotor_player.volume_db = -8.0
	add_child(_rotor_player)

	_wash_player = AudioStreamPlayer.new()
	_wash_player.stream = _fx_streams["prop_wash_loop"]
	_wash_player.volume_db = -20.0
	add_child(_wash_player)

	_fx_player = AudioStreamPlayer.new()
	_fx_player.volume_db = -2.0
	add_child(_fx_player)

	_warn_player = AudioStreamPlayer.new()
	_warn_player.volume_db = -4.0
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

func _normalize(buf: PackedFloat32Array, target_peak: float = 0.88) -> void:
	var peak := 0.0001
	for s in buf:
		peak = maxf(peak, absf(s))
	var gain := target_peak / peak
	for i in range(buf.size()):
		buf[i] = clampf(buf[i] * gain, -1.0, 1.0)

func _make_rotor_loop() -> AudioStreamWAV:
	# 1.0s seamless loop: 4 detuned brushless quadcopter motors (integer Hz)
	var n := MIX_RATE
	var buf := PackedFloat32Array()
	buf.resize(n)
	var motor_freqs := [204.0, 211.0, 217.0, 223.0]
	var harmonics := [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 8.0]
	var h_weights := [0.40, 1.00, 0.72, 0.48, 0.30, 0.18, 0.09]
	for i in range(n):
		var t := float(i) / float(n)
		var sig := 0.0
		# Warm sub-harmonic chassis/prop body resonance
		sig += 0.28 * sin(TAU * 106.0 * t) + 0.24 * sin(TAU * 110.0 * t)
		for m in range(motor_freqs.size()):
			var f0: float = motor_freqs[m]
			var ph_off := float(m) * 1.37
			for h in range(harmonics.size()):
				var fh: float = f0 * harmonics[h]
				sig += h_weights[h] * sin(TAU * fh * t + ph_off)
		# Subtle blade-slap pulse at 34 Hz & 41 Hz
		var slap := 1.0 + 0.14 * sin(TAU * 34.0 * t) + 0.10 * sin(TAU * 41.0 * t)
		buf[i] = sig * slap
	_normalize(buf, 0.90)
	return _pack_wav(buf, true)

func _make_prop_wash_loop() -> AudioStreamWAV:
	# 1.0s seamless loop: band-shaped prop-wash turbulence + brushless ESC whine
	var n := MIX_RATE
	var raw := PackedFloat32Array()
	raw.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4209
	var lp := 0.0
	var hp_prev := 0.0
	var prev_x := 0.0
	for i in range(n):
		var x := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, x, 0.24)
		# Simple DC-blocking band shaping so turbulence sits in 300-2200 Hz
		var hp := lp - prev_x + 0.94 * hp_prev
		prev_x = lp
		hp_prev = hp
		raw[i] = hp

	# Circular crossfade over seam for zero-click loop
	var buf := PackedFloat32Array()
	buf.resize(n)
	var xfade := 2048
	for i in range(n):
		var t := float(i) / float(n)
		var w := raw[i]
		if i < xfade:
			var a := float(i) / float(xfade)
			w = lerpf(raw[n - xfade + i], raw[i], a)
		var chop := 0.68 + 0.22 * sin(TAU * 11.0 * t) + 0.12 * sin(TAU * 17.0 * t)
		var esc_whine := 0.11 * sin(TAU * 2420.0 * t) + 0.09 * sin(TAU * 2465.0 * t)
		buf[i] = w * chop + esc_whine
	_normalize(buf, 0.85)
	return _pack_wav(buf, true)

func _make_audio_test() -> AudioStreamWAV:
	var n := int(0.46 * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t := float(i) / float(MIX_RATE)
		var sig := 0.0
		if t < 0.16:
			var f := 880.0 if t < 0.08 else 1175.0
			var u := fmod(t, 0.08) / 0.08
			var env := sin(minf(u / 0.12, 1.0) * PI * 0.5) * pow(maxf(0.0, 1.0 - u), 0.7)
			sig = sin(TAU * f * t) * env * 0.62
		else:
			var u2 := (t - 0.16) / 0.30
			var rev := sin(u2 * PI)
			var f0 := lerpf(190.0, 290.0, sin(u2 * PI * 0.85))
			var motor := sin(TAU * f0 * t) * 0.45 + sin(TAU * f0 * 2.0 * t) * 0.55 + sin(TAU * f0 * 3.0 * t) * 0.35 + sin(TAU * f0 * 4.0 * t) * 0.22
			sig = motor * rev * 0.42
		buf[i] = sig
	_normalize(buf, 0.86)
	return _pack_wav(buf, false)

func _make_tones(notes: Array, wave: String = "sine", amp: float = 0.62) -> AudioStreamWAV:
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
					sig = 0.65 if sin(ph) >= 0.0 else -0.65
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
		buf[i] = (rng.randf_range(-0.6, 0.6) + click) * env * 0.78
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
		var thud := sin(TAU * lerpf(160.0, 52.0, u) * t)
		var grit := rng.randf_range(-0.6, 0.6) * exp(-u * 8.0)
		buf[i] = (thud * 0.65 + grit) * exp(-u * 5.8) * 0.90
	return _pack_wav(buf, false)

func _build_streams() -> void:
	_fx_streams["rotor_loop"] = _make_rotor_loop()
	_fx_streams["prop_wash_loop"] = _make_prop_wash_loop()
	_fx_streams["audio_test"] = _make_audio_test()
	_fx_streams["arm"] = _make_tones([[587.0, 0.06], [784.0, 0.06], [1046.0, 0.09], [1175.0, 0.14]], "tri", 0.72)
	_fx_streams["disarm"] = _make_tones([[659.0, 0.08], [440.0, 0.14]], "tri", 0.62)
	_fx_streams["photo"] = _make_shutter()
	_fx_streams["rec_start"] = _make_tones([[880.0, 0.06], [1174.0, 0.11]], "sine", 0.65)
	_fx_streams["rec_stop"] = _make_tones([[987.0, 0.06], [659.0, 0.12]], "sine", 0.62)
	_fx_streams["checkpoint"] = _make_tones([[784.0, 0.07], [1046.0, 0.12], [1318.0, 0.14]], "tri", 0.72)
	_fx_streams["medal"] = _make_tones([[523.0, 0.09], [659.0, 0.09], [784.0, 0.09], [1046.0, 0.24]], "tri", 0.74)
	_fx_streams["collision"] = _make_collision()
	_fx_streams["copilot_radio"] = _make_tones([[1046.0, 0.06], [0.0, 0.03], [1318.0, 0.09]], "sine", 0.68)
	_fx_streams["rth_beep"] = _make_tones([[880.0, 0.10]], "sine", 0.52)
	_fx_streams["warn_beep"] = _make_tones([[1100.0, 0.08], [760.0, 0.10]], "sq", 0.50)
	_fx_streams["ui_select"] = _make_tones([[660.0, 0.035], [880.0, 0.050]], "tri", 0.52)
	_fx_streams["game_start"] = _make_tones([[523.0, 0.065], [659.0, 0.065], [784.0, 0.065], [1046.0, 0.16]], "tri", 0.72)
	_fx_streams["countdown_tick"] = _make_tones([[988.0, 0.050]], "sq", 0.50)
	_fx_streams["new_record"] = _make_tones([[523.0, 0.07], [659.0, 0.07], [784.0, 0.07], [1046.0, 0.08], [1318.0, 0.09], [1568.0, 0.24]], "tri", 0.75)
	_fx_streams["timeout"] = _make_tones([[440.0, 0.10], [370.0, 0.10], [311.0, 0.11], [261.0, 0.22]], "tri", 0.64)

func _short_device_label(dev_name: String) -> String:
	var low := dev_name.to_lower()
	if dev_name == "Default" or low.is_empty():
		return "PADRÃO"
	if "hdmi" in low or "displayport" in low:
		return "HDMI"
	if "jbl" in low or "bluez" in low or "bluetooth" in low:
		return "BT"
	if "headphone" in low or "fone" in low:
		return "FONE"
	if "usb" in low:
		return "USB"
	var clean := dev_name.strip_edges().to_upper()
	if clean.length() > 8:
		clean = clean.substr(0, 8)
	return clean

func configure_output(preference: String = "hdmi") -> String:
	var pref := preference.strip_edges().to_lower()
	if _headless:
		output_device_label = "HDMI" if pref == "hdmi" else "PADRÃO"
		return output_device_label

	var devices := AudioServer.get_output_device_list()
	if devices.is_empty():
		output_device_label = "PADRÃO"
		return output_device_label

	var chosen := "Default"
	if pref == "hdmi" or pref == "auto":
		for d in devices:
			var low := str(d).to_lower()
			if "hdmi" in low or "displayport" in low:
				chosen = str(d)
				break
	elif pref != "default" and not pref.is_empty():
		for d in devices:
			if pref in str(d).to_lower():
				chosen = str(d)
				break

	if chosen in devices:
		AudioServer.output_device = chosen
	output_device_label = _short_device_label(AudioServer.output_device)
	if AudioServer.output_device == "Default":
		var env_sink := OS.get_environment("PULSE_SINK")
		if not env_sink.is_empty():
			output_device_label = _short_device_label(env_sink)
	return output_device_label

func cycle_output_device() -> String:
	if _headless:
		output_device_label = "PADRÃO" if output_device_label == "HDMI" else "HDMI"
		return output_device_label

	var devices := AudioServer.get_output_device_list()
	if devices.is_empty():
		return output_device_label

	var cur := AudioServer.output_device
	var idx := -1
	for i in range(devices.size()):
		if str(devices[i]) == cur:
			idx = i
			break
	var nxt := str(devices[(idx + 1) % devices.size()])
	AudioServer.output_device = nxt
	output_device_label = _short_device_label(nxt)
	play_event("audio_test")
	return output_device_label

func toggle_mute() -> bool:
	muted = not muted
	if muted and not _headless:
		_spool = 0.0
		if _rotor_player != null and _rotor_player.playing:
			_rotor_player.stop()
		if _wash_player != null and _wash_player.playing:
			_wash_player.stop()
		if _warn_player != null and _warn_player.playing:
			_warn_player.stop()
	elif not muted:
		play_event("audio_test")
	return muted

func play_event(ev_name: String) -> void:
	if muted or _headless or _fx_player == null:
		return
	var stream: AudioStreamWAV = _fx_streams.get(ev_name)
	if stream == null:
		return
	_fx_player.stream = stream
	_fx_player.play()

func update_flight(active: bool, airborne: bool, speed_ms: float, wind_ms: float, mode_idx: int, climb_ms: float = 0.0, cam_dist: float = 3.0) -> void:
	if _headless or _rotor_player == null or _wash_player == null:
		return
	if muted:
		_spool = 0.0
		if _rotor_player.playing:
			_rotor_player.stop()
		if _wash_player.playing:
			_wash_player.stop()
		return

	var target_spool := 0.0
	if active:
		target_spool = 0.92 if airborne else 0.45
	var step := clampf(get_process_delta_time(), 0.005, 0.05) * (3.2 if active else 2.2)
	_spool = move_toward(_spool, target_spool, step)

	if not active and _spool <= 0.02:
		_spool = 0.0
		if _rotor_player.playing:
			_rotor_player.stop()
		if _wash_player.playing:
			_wash_player.stop()
		return

	if not _rotor_player.playing:
		_rotor_player.play()
	if not _wash_player.playing:
		_wash_player.play()

	var climb_load := clampf(climb_ms * 0.045, -0.10, 0.22)
	var base_pitch := lerpf(0.60, 1.00 if airborne else 0.76, clampf(_spool / 0.85, 0.0, 1.0))
	var dyn_pitch := clampf(speed_ms * 0.030 + wind_ms * 0.010 + float(mode_idx) * 0.065 + climb_load, -0.08, 0.56)
	var target_pitch := clampf(base_pitch + dyn_pitch, 0.55, 1.52)
	_rotor_player.pitch_scale = lerpf(_rotor_player.pitch_scale, target_pitch, 0.22)
	_wash_player.pitch_scale = lerpf(_wash_player.pitch_scale, clampf(0.85 + dyn_pitch * 0.85, 0.70, 1.45), 0.20)

	var dist_att := clampf(maxf(0.0, cam_dist - 4.0) * 0.16, 0.0, 9.0)
	var rotor_db := -34.0
	var wash_db := -40.0
	if active:
		var idle_or_flight_rotor := -8.0 if not airborne else clampf(-4.2 + speed_ms * 0.28 + maxf(0.0, climb_ms) * 0.45 + float(mode_idx) * 0.6, -4.5, -0.5)
		var idle_or_flight_wash := -22.0 if not airborne else clampf(-13.5 + speed_ms * 0.52 + wind_ms * 0.22 + maxf(0.0, climb_ms) * 0.6, -14.0, -5.0)
		rotor_db = lerpf(-28.0, idle_or_flight_rotor, clampf(_spool / 0.45, 0.0, 1.0)) - dist_att
		wash_db = lerpf(-34.0, idle_or_flight_wash, clampf(_spool / 0.45, 0.0, 1.0)) - dist_att
	else:
		rotor_db = lerpf(-36.0, -7.5, _spool) - dist_att
		wash_db = lerpf(-42.0, -15.0, _spool) - dist_att

	_rotor_player.volume_db = lerpf(_rotor_player.volume_db, rotor_db, 0.22)
	_wash_player.volume_db = lerpf(_wash_player.volume_db, wash_db, 0.22)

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
