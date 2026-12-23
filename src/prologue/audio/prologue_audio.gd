class_name PrologueAudio
extends Node

const MIX_RATE: int = 44100
const POOL_SIZE: int = 8
const BUS_PROLOGUE_AMB: StringName = &"PrologueAmb"
const BUS_PROLOGUE_SFX: StringName = &"PrologueSfx"

var muted: bool = false
var master_volume: float = 0.85
var sfx_volume: float = 0.85
var ambience_volume: float = 0.60
var current_area_id: String = ""
var battle_ducked: bool = false

var _amb_beds: Dictionary[String, AudioStreamWAV] = {}
var _sfx_streams: Dictionary[String, AudioStreamWAV] = {}
var _footstep_takes: Array[AudioStreamWAV] = []
var _last_step_idx: int = -1
var _players: Array[AudioStreamPlayer] = []
var _amb_a: AudioStreamPlayer = null
var _amb_b: AudioStreamPlayer = null
var _amb_active_is_a: bool = true
var _xfade_tw: Tween = null
var _duck_tw: Tween = null
var _noise_state: int = 20261224
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 3981224
	_ensure_buses()
	_build_players()
	_generate_all_streams()
	_apply_bus_volumes()


func _ensure_buses() -> void:
	var master_idx: int = AudioServer.get_bus_index(&"Master")
	if master_idx >= 0 and AudioServer.get_bus_effect_count(master_idx) == 0:
		var lim: AudioEffectLimiter = AudioEffectLimiter.new()
		lim.ceiling_db = -1.0
		AudioServer.add_bus_effect(master_idx, lim)
	for bname: StringName in [BUS_PROLOGUE_AMB, BUS_PROLOGUE_SFX]:
		if AudioServer.get_bus_index(bname) == -1:
			AudioServer.add_bus()
			var idx: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bname)
			AudioServer.set_bus_send(idx, &"Master")


func _build_players() -> void:
	_players = []
	for _i: int in range(POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.bus = BUS_PROLOGUE_SFX
		add_child(p)
		_players.append(p)
	_amb_a = AudioStreamPlayer.new()
	_amb_a.bus = BUS_PROLOGUE_AMB
	add_child(_amb_a)
	_amb_b = AudioStreamPlayer.new()
	_amb_b.bus = BUS_PROLOGUE_AMB
	add_child(_amb_b)


func set_master_volume(slider01: float) -> void:
	master_volume = clampf(slider01, 0.0, 1.0)
	_apply_bus_volumes()


func set_sfx_volume(slider01: float) -> void:
	sfx_volume = clampf(slider01, 0.0, 1.0)
	_apply_bus_volumes()


func set_ambience_volume(slider01: float) -> void:
	ambience_volume = clampf(slider01, 0.0, 1.0)
	_apply_bus_volumes()


func set_muted(is_muted: bool) -> void:
	muted = is_muted
	_apply_bus_volumes()


func _apply_bus_volumes() -> void:
	_set_bus_gain(&"Master", master_volume)
	_set_bus_gain(BUS_PROLOGUE_SFX, sfx_volume)
	_set_bus_gain(BUS_PROLOGUE_AMB, 0.0 if battle_ducked else ambience_volume)


func _set_bus_gain(bus_name: StringName, slider01: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var g: float = slider01 * slider01
	AudioServer.set_bus_mute(idx, muted or slider01 <= 0.001)
	if g > 0.0001:
		AudioServer.set_bus_volume_db(idx, linear_to_db(g))


func set_area_ambience(area_id: String, fade_sec: float = 0.65) -> void:
	if area_id == current_area_id:
		return
	current_area_id = area_id
	if DisplayServer.get_name() == "headless" or _amb_a == null or _amb_b == null:
		return
	if not _amb_beds.has(area_id):
		return
	var incoming: AudioStreamPlayer = _amb_b if _amb_active_is_a else _amb_a
	var outgoing: AudioStreamPlayer = _amb_a if _amb_active_is_a else _amb_b
	_amb_active_is_a = not _amb_active_is_a
	incoming.stream = _amb_beds[area_id]
	incoming.volume_db = -48.0
	incoming.play()
	if _xfade_tw != null and _xfade_tw.is_valid():
		_xfade_tw.kill()
	if not is_inside_tree():
		incoming.volume_db = -14.0
		outgoing.stop()
		return
	_xfade_tw = create_tween()
	_xfade_tw.set_ignore_time_scale(true)
	_xfade_tw.set_parallel(true)
	_xfade_tw.tween_property(incoming, "volume_db", -14.0, fade_sec)
	_xfade_tw.tween_property(outgoing, "volume_db", -52.0, fade_sec)
	_xfade_tw.chain().tween_callback(outgoing.stop)


func set_battle_ducked(active: bool) -> void:
	battle_ducked = active
	if DisplayServer.get_name() == "headless":
		return
	var idx: int = AudioServer.get_bus_index(BUS_PROLOGUE_AMB)
	if idx < 0:
		return
	if _duck_tw != null and _duck_tw.is_valid():
		_duck_tw.kill()
	if active:
		AudioServer.set_bus_mute(idx, true)
	else:
		_apply_bus_volumes()


func get_area_bed_ids() -> Array[String]:
	var out: Array[String] = []
	for k: String in _amb_beds.keys():
		out.append(k)
	out.sort()
	return out


func get_sfx_names() -> Array[String]:
	var out: Array[String] = []
	for k: String in _sfx_streams.keys():
		out.append(k)
	out.sort()
	return out


func play_sfx(sfx_name: String, volume_db: float = -8.0, pitch_mult: float = 1.0) -> void:
	if muted or DisplayServer.get_name() == "headless":
		return
	var wav: AudioStreamWAV = null
	if sfx_name == "footstep" and not _footstep_takes.is_empty():
		var pick: int = _rng.randi_range(0, _footstep_takes.size() - 1)
		if pick == _last_step_idx and _footstep_takes.size() > 1:
			pick = (pick + 1) % _footstep_takes.size()
		_last_step_idx = pick
		wav = _footstep_takes[pick]
	elif _sfx_streams.has(sfx_name):
		wav = _sfx_streams[sfx_name]
	if wav == null:
		return
	var chosen: AudioStreamPlayer = null
	for p: AudioStreamPlayer in _players:
		if not p.playing:
			chosen = p
			break
	if chosen == null and not _players.is_empty():
		chosen = _players[0]
	if chosen == null:
		return
	chosen.bus = BUS_PROLOGUE_SFX
	chosen.stream = wav
	chosen.volume_db = volume_db
	chosen.pitch_scale = clampf(pitch_mult * _rng.randf_range(0.96, 1.04), 0.5, 2.0)
	chosen.play()


func _next_noise() -> float:
	_noise_state = (_noise_state * 1664525 + 1013904223) & 0x7FFFFFFF
	return (float(_noise_state) / 1073741824.0) - 1.0


func _pack_wav_stereo(left: PackedFloat32Array, right: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var n: int = mini(left.size(), right.size())
	var data: PackedByteArray = PackedByteArray()
	data.resize(n * 4)
	for i: int in range(n):
		var sl: float = clampf(left[i], -0.92, 0.92)
		var sr: float = clampf(right[i], -0.92, 0.92)
		data.encode_s16(i * 4, int(roundf(sl * 32767.0)))
		data.encode_s16(i * 4 + 2, int(roundf(sr * 32767.0)))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = true
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = n
	return wav


func _generate_all_streams() -> void:
	# 6 distinct zone ambient beds + title bed (2.8s seamless stereo loops)
	_amb_beds["title"] = _make_bed_title(2.8, 0.20)
	_amb_beds["p1_pipe"] = _make_bed_pipe(2.8, 0.22)
	_amb_beds["p2_homes"] = _make_bed_homes(2.8, 0.20)
	_amb_beds["p3_bridge"] = _make_bed_bridge(2.8, 0.23)
	_amb_beds["p4_market"] = _make_bed_market(2.8, 0.21)
	_amb_beds["p5_dock"] = _make_bed_dock(2.8, 0.22)
	_amb_beds["p6_launch"] = _make_bed_launch(2.8, 0.24)

	# 3 varied metal-grate footsteps
	_footstep_takes = []
	for ti: int in range(3):
		_noise_state = 9101 + ti * 3571
		_footstep_takes.append(_make_footstep(0.065, 0.24, 150.0 + float(ti) * 18.0))
	_sfx_streams["footstep"] = _footstep_takes[0]

	_sfx_streams["ui_hover"] = _make_sweep(0.032, 620.0, 760.0, 0.14)
	_sfx_streams["ui_click"] = _make_click(0.055, 0.26)
	_sfx_streams["dialogue_blip"] = _make_sweep(0.026, 480.0, 520.0, 0.10)
	_sfx_streams["clue_get"] = _make_chord([523.25, 659.25, 783.99, 1046.50], 0.085, 0.30)
	_sfx_streams["synth_ok"] = _make_chord([440.0, 554.37, 659.25, 880.0, 1108.73], 0.09, 0.34)
	_sfx_streams["synth_fail"] = _make_chord([240.0, 195.0], 0.09, 0.28)
	_sfx_streams["wire_snap"] = _make_click(0.085, 0.34)
	_sfx_streams["term_key"] = _make_sweep(0.038, 920.0, 880.0, 0.20)
	_sfx_streams["term_err"] = _make_chord([185.0, 140.0], 0.11, 0.32)
	_sfx_streams["term_unlock"] = _make_chord([392.0, 523.25, 659.25, 783.99], 0.10, 0.36)
	_sfx_streams["door_slide"] = _make_door_slide(0.36, 0.32)
	_sfx_streams["leak_fix"] = _make_leak_fix(0.24, 0.34)
	_sfx_streams["takeoff"] = _make_takeoff_swell(0.90, 0.42)


func _make_bed_title(dur: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var bl: PackedFloat32Array = PackedFloat32Array()
	var br: PackedFloat32Array = PackedFloat32Array()
	bl.resize(n)
	br.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(n)
		var sec: float = float(i) / float(MIX_RATE)
		var env: float = 0.72 + 0.28 * sin(t * TAU)
		bl[i] = (sin(TAU * 55.0 * sec) * 0.34 + sin(TAU * 110.0 * sec) * 0.16 + sin(TAU * 164.81 * sec) * 0.10) * env * amp
		br[i] = (sin(TAU * 55.15 * sec) * 0.34 + sin(TAU * 109.8 * sec) * 0.16 + sin(TAU * 196.0 * sec) * 0.09) * env * amp
	return _pack_wav_stereo(bl, br, true)


func _make_bed_pipe(dur: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var bl: PackedFloat32Array = PackedFloat32Array()
	var br: PackedFloat32Array = PackedFloat32Array()
	bl.resize(n)
	br.resize(n)
	var lp_l: float = 0.0
	var lp_r: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		var sec: float = float(i) / float(MIX_RATE)
		lp_l = lp_l * 0.988 + _next_noise() * 0.012
		lp_r = lp_r * 0.988 + _next_noise() * 0.012
		var drone: float = sin(TAU * 48.0 * sec) * 0.36 + sin(TAU * 72.0 * sec) * 0.14
		var drip: float = 0.0
		var dt1: float = fposmod(t - 0.22, 1.0)
		if dt1 < 0.03:
			drip += sin(TAU * (980.0 + dt1 * 4800.0) * dt1) * exp(-120.0 * dt1) * 0.45
		var dt2: float = fposmod(t - 0.74, 1.0)
		if dt2 < 0.03:
			drip += sin(TAU * (820.0 + dt2 * 4200.0) * dt2) * exp(-120.0 * dt2) * 0.35
		bl[i] = (drone + lp_l * 1.6 + drip * 0.85) * amp
		br[i] = (drone + lp_r * 1.6 + drip * 0.55) * amp
	return _pack_wav_stereo(bl, br, true)


func _make_bed_homes(dur: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var bl: PackedFloat32Array = PackedFloat32Array()
	var br: PackedFloat32Array = PackedFloat32Array()
	bl.resize(n)
	br.resize(n)
	var lp_l: float = 0.0
	var lp_r: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		var sec: float = float(i) / float(MIX_RATE)
		lp_l = lp_l * 0.97 + _next_noise() * 0.03
		lp_r = lp_r * 0.97 + _next_noise() * 0.03
		var lamp_hum: float = sin(TAU * 100.0 * sec) * 0.14 + sin(TAU * 200.0 * sec) * 0.05
		var breeze: float = 0.65 + 0.35 * sin(t * TAU)
		bl[i] = (lp_l * 1.3 * breeze + lamp_hum) * amp
		br[i] = (lp_r * 1.3 * breeze + lamp_hum * 0.85) * amp
	return _pack_wav_stereo(bl, br, true)


func _make_bed_bridge(dur: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var bl: PackedFloat32Array = PackedFloat32Array()
	var br: PackedFloat32Array = PackedFloat32Array()
	bl.resize(n)
	br.resize(n)
	var lp_l: float = 0.0
	var lp_r: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		var sec: float = float(i) / float(MIX_RATE)
		var a_l: float = 0.04 + 0.08 * (0.5 + 0.5 * sin(t * TAU))
		var a_r: float = 0.04 + 0.08 * (0.5 + 0.5 * sin(t * TAU + 0.8))
		lp_l = lp_l * (1.0 - a_l) + _next_noise() * a_l
		lp_r = lp_r * (1.0 - a_r) + _next_noise() * a_r
		var canopy_em: float = sin(TAU * 185.0 * sec) * 0.07 * (0.6 + 0.4 * sin(t * TAU * 2.0))
		bl[i] = (lp_l * 1.7 + canopy_em) * amp
		br[i] = (lp_r * 1.7 - canopy_em * 0.8) * amp
	return _pack_wav_stereo(bl, br, true)


func _make_bed_market(dur: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var bl: PackedFloat32Array = PackedFloat32Array()
	var br: PackedFloat32Array = PackedFloat32Array()
	bl.resize(n)
	br.resize(n)
	var lp_l: float = 0.0
	var lp_r: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		var sec: float = float(i) / float(MIX_RATE)
		lp_l = lp_l * 0.94 + _next_noise() * 0.06
		lp_r = lp_r * 0.94 + _next_noise() * 0.06
		var warm: float = sin(TAU * 65.4 * sec) * 0.24 + sin(TAU * 98.0 * sec) * 0.14
		var murmur: float = (0.7 + 0.3 * sin(t * TAU * 3.0))
		bl[i] = (warm + lp_l * 1.15 * murmur) * amp
		br[i] = (warm + lp_r * 1.15 * murmur) * amp
	return _pack_wav_stereo(bl, br, true)


func _make_bed_dock(dur: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var bl: PackedFloat32Array = PackedFloat32Array()
	var br: PackedFloat32Array = PackedFloat32Array()
	bl.resize(n)
	br.resize(n)
	var lp_l: float = 0.0
	var lp_r: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		var sec: float = float(i) / float(MIX_RATE)
		lp_l = lp_l * 0.985 + _next_noise() * 0.015
		lp_r = lp_r * 0.985 + _next_noise() * 0.015
		var hall: float = sin(TAU * 41.2 * sec) * 0.38 + sin(TAU * 82.4 * sec) * 0.18 + sin(TAU * 123.6 * sec) * 0.08
		var swell: float = 0.8 + 0.2 * sin(t * TAU)
		bl[i] = (hall * swell + lp_l * 1.5) * amp
		br[i] = (hall * swell + lp_r * 1.5) * amp
	return _pack_wav_stereo(bl, br, true)


func _make_bed_launch(dur: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var bl: PackedFloat32Array = PackedFloat32Array()
	var br: PackedFloat32Array = PackedFloat32Array()
	bl.resize(n)
	br.resize(n)
	var lp_l: float = 0.0
	var lp_r: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		var sec: float = float(i) / float(MIX_RATE)
		lp_l = lp_l * 0.95 + _next_noise() * 0.05
		lp_r = lp_r * 0.95 + _next_noise() * 0.05
		var sub: float = sin(TAU * 52.0 * sec) * 0.36 + sin(TAU * 104.0 * sec) * 0.16
		var wind: float = 0.72 + 0.28 * sin(t * TAU)
		bl[i] = (sub + lp_l * 1.45 * wind) * amp
		br[i] = (sub + lp_r * 1.45 * wind) * amp
	return _pack_wav_stereo(bl, br, true)


func _make_footstep(dur: float, amp: float, f0: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var bl: PackedFloat32Array = PackedFloat32Array()
	var br: PackedFloat32Array = PackedFloat32Array()
	bl.resize(n)
	br.resize(n)
	var ph: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		ph += TAU * lerpf(f0, 58.0, t) / float(MIX_RATE)
		var env: float = exp(-14.0 * t)
		var s: float = (sin(ph) * 0.55 + _next_noise() * 0.35 * exp(-22.0 * t)) * env * amp
		bl[i] = s
		br[i] = s * 0.94
	return _pack_wav_stereo(bl, br)


func _make_sweep(dur: float, f0: float, f1: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var bl: PackedFloat32Array = PackedFloat32Array()
	bl.resize(n)
	var ph: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		ph += TAU * lerpf(f0, f1, t) / float(MIX_RATE)
		var env: float = exp(-6.0 * t) * minf(1.0, float(i) / 48.0)
		bl[i] = sin(ph) * env * amp
	return _pack_wav_stereo(bl, bl)


func _make_click(dur: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var bl: PackedFloat32Array = PackedFloat32Array()
	bl.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(n)
		var sec: float = float(i) / float(MIX_RATE)
		var body: float = sin(TAU * 240.0 * sec) * 0.45 + sin(TAU * 680.0 * sec) * 0.28
		var snap: float = _next_noise() * exp(-24.0 * t) * 0.45
		bl[i] = (body * exp(-10.0 * t) + snap) * amp
	return _pack_wav_stereo(bl, bl)


func _make_chord(notes: Array[float], note_dur: float, amp: float) -> AudioStreamWAV:
	var per: int = maxi(1, int(roundf(note_dur * float(MIX_RATE))))
	var total: int = per * notes.size()
	var bl: PackedFloat32Array = PackedFloat32Array()
	var br: PackedFloat32Array = PackedFloat32Array()
	bl.resize(total)
	br.resize(total)
	for ni: int in range(notes.size()):
		var freq: float = notes[ni]
		for j: int in range(per):
			var idx: int = ni * per + j
			var t: float = float(j) / float(per)
			var sec: float = float(j) / float(MIX_RATE)
			var env: float = exp(-3.4 * t) * minf(1.0, float(j) / 50.0)
			bl[idx] = (sin(TAU * freq * sec) * 0.72 + sin(TAU * freq * 2.0 * sec) * 0.22) * env * amp
			br[idx] = (sin(TAU * freq * 1.003 * sec) * 0.72 + sin(TAU * freq * 2.0 * sec) * 0.22) * env * amp
	return _pack_wav_stereo(bl, br)


func _make_door_slide(dur: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var bl: PackedFloat32Array = PackedFloat32Array()
	var br: PackedFloat32Array = PackedFloat32Array()
	bl.resize(n)
	br.resize(n)
	var lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		var sec: float = float(i) / float(MIX_RATE)
		lp = lp * 0.88 + _next_noise() * 0.12
		var env: float = sin(t * PI)
		var mech: float = sin(TAU * lerpf(90.0, 140.0, t) * sec) * 0.35 + lp * 0.85
		bl[i] = mech * env * amp
		br[i] = mech * env * amp * 0.92
	return _pack_wav_stereo(bl, br)


func _make_leak_fix(dur: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var bl: PackedFloat32Array = PackedFloat32Array()
	bl.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(n)
		var sec: float = float(i) / float(MIX_RATE)
		var hiss: float = _next_noise() * (1.0 - t) * exp(-3.0 * t) * 0.55
		var clank: float = sin(TAU * 360.0 * sec) * exp(-12.0 * maxf(0.0, t - 0.25)) * (0.65 if t >= 0.25 else 0.0)
		bl[i] = (hiss + clank) * amp
	return _pack_wav_stereo(bl, bl)


func _make_takeoff_swell(dur: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var bl: PackedFloat32Array = PackedFloat32Array()
	var br: PackedFloat32Array = PackedFloat32Array()
	bl.resize(n)
	br.resize(n)
	var lp: float = 0.0
	var ph: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		ph += TAU * lerpf(42.0, 165.0, t * t) / float(MIX_RATE)
		lp = lp * 0.85 + _next_noise() * 0.15
		var env: float = smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(0.75, 1.0, t))
		var s: float = (sin(ph) * 0.58 + lp * 0.92) * env * amp
		bl[i] = s
		br[i] = s * 0.96
	return _pack_wav_stereo(bl, br)


func _exit_tree() -> void:
	if _xfade_tw != null and _xfade_tw.is_valid():
		_xfade_tw.kill()
	if _duck_tw != null and _duck_tw.is_valid():
		_duck_tw.kill()
