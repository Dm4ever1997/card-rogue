class_name SfxSynth
extends Node

const MIX_RATE: int = 22050
const POOL_SIZE: int = 8
const SFX_BUS_NAME: StringName = &"SFX"
const UI_BUS_NAME: StringName = &"UI"
const AMB_BUS_NAME: StringName = &"Ambience"
const UI_SOUNDS: Array[String] = [
	"card_hover", "ui_hover", "ui_click", "card_draw", "card_discard", "node_enter", "coin_gain",
]

var muted: bool = false
var _streams: Dictionary[String, AudioStreamWAV] = {}
var _players: Array[AudioStreamPlayer] = []
var _amb_player: AudioStreamPlayer = null
var _bus_sliders: Dictionary[String, float] = {
	"Master": 0.85,
	"SFX": 0.88,
	"UI": 0.72,
	"Ambience": 0.48,
}
var _noise_state: int = 123456789
var _pitch_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_pitch_rng.seed = 424242
	_ensure_buses()
	_build_pool()
	_generate_all_streams()
	_apply_all_bus_volumes()
	_start_ambience()


func _ensure_buses() -> void:
	for bname: StringName in [SFX_BUS_NAME, UI_BUS_NAME, AMB_BUS_NAME]:
		if AudioServer.get_bus_index(bname) == -1:
			AudioServer.add_bus()
			var idx: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bname)
			AudioServer.set_bus_send(idx, &"Master")


func _build_pool() -> void:
	_players = []
	for _i: int in range(POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.bus = SFX_BUS_NAME
		add_child(p)
		_players.append(p)
	_amb_player = AudioStreamPlayer.new()
	_amb_player.bus = AMB_BUS_NAME
	add_child(_amb_player)


func _start_ambience() -> void:
	if DisplayServer.get_name() == "headless" or _amb_player == null:
		return
	_amb_player.stream = _make_industrial_drone(2.6, 0.22)
	_amb_player.volume_db = -18.0
	_amb_player.play()


func set_overdrive_ambience(active: bool) -> void:
	if _amb_player == null or DisplayServer.get_name() == "headless":
		return
	_amb_player.pitch_scale = 1.24 if active else 1.0
	_amb_player.volume_db = -13.0 if active else -18.0


func set_bus_slider(bus_name: StringName, slider01: float) -> void:
	var val: float = clampf(slider01, 0.0, 1.0)
	_bus_sliders[str(bus_name)] = val
	_apply_bus_volume(bus_name, val)


func get_bus_slider(bus_name: StringName) -> float:
	return float(_bus_sliders.get(str(bus_name), 0.8))


func _apply_all_bus_volumes() -> void:
	for bname: StringName in [&"Master", SFX_BUS_NAME, UI_BUS_NAME, AMB_BUS_NAME]:
		_apply_bus_volume(bname, float(_bus_sliders.get(str(bname), 0.8)))


func _apply_bus_volume(bus_name: StringName, slider01: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var gain: float = slider01 * slider01
	AudioServer.set_bus_mute(idx, muted or slider01 <= 0.001)
	if gain > 0.0001:
		AudioServer.set_bus_volume_db(idx, linear_to_db(gain))


func set_muted(is_muted: bool) -> void:
	muted = is_muted
	_apply_all_bus_volumes()


func get_stream_names() -> Array[String]:
	var names: Array[String] = []
	for k: String in _streams.keys():
		names.append(k)
	names.sort()
	return names


func play(sfx_name: String, volume_db: float = -8.0) -> void:
	if muted or DisplayServer.get_name() == "headless":
		return
	if not _streams.has(sfx_name):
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
	chosen.bus = UI_BUS_NAME if UI_SOUNDS.has(sfx_name) else SFX_BUS_NAME
	chosen.stream = _streams[sfx_name]
	chosen.volume_db = volume_db
	chosen.pitch_scale = _pitch_rng.randf_range(0.95, 1.06)
	chosen.play()


func _generate_all_streams() -> void:
	_streams["card_hover"] = _make_tone_sweep(0.042, 520.0, 690.0, 0.14, 0.06)
	_streams["card_play"] = _make_tone_sweep(0.11, 440.0, 220.0, 0.34, 0.18)
	_streams["card_draw"] = _make_paper_whoosh(0.09, 0.22, 1.0)
	_streams["card_discard"] = _make_paper_whoosh(0.10, 0.20, -1.0)
	_streams["ui_hover"] = _make_tone_sweep(0.032, 640.0, 740.0, 0.10, 0.0)
	_streams["ui_click"] = _make_metallic_clank(0.06, 0.28)
	_streams["node_enter"] = _make_chord_sweep(0.16, 260.0, 390.0, 390.0, 520.0, 0.24)
	_streams["coin_gain"] = _make_arpeggio([880.0, 1174.66], 0.055, 0.26)
	_streams["forge_upgrade"] = _make_metallic_clank(0.24, 0.52)
	_streams["boss_roar"] = _make_overdrive_siren(0.55, 0.55)
	_streams["shift"] = _make_chord_sweep(0.19, 320.0, 640.0, 480.0, 960.0, 0.36)
	_streams["hit"] = _make_tone_sweep(0.10, 260.0, 82.0, 0.45, 0.35)
	_streams["heavy_hit"] = _make_tone_sweep(0.20, 175.0, 42.0, 0.62, 0.48)
	_streams["collision"] = _make_metallic_clank(0.16, 0.55)
	_streams["explosion"] = _make_noise_boom(0.36, 0.65)
	_streams["shield"] = _make_chord_sweep(0.22, 420.0, 560.0, 630.0, 840.0, 0.32)
	_streams["overdrive"] = _make_overdrive_siren(0.45, 0.58)
	_streams["turn_start"] = _make_chord_sweep(0.18, 392.0, 523.25, 587.33, 783.99, 0.28)
	_streams["victory"] = _make_arpeggio([523.25, 659.25, 783.99, 1046.5], 0.095, 0.38)
	_streams["defeat"] = _make_arpeggio([329.63, 277.18, 220.0, 164.81], 0.13, 0.38)


func _next_noise() -> float:
	_noise_state = (_noise_state * 1664525 + 1013904223) & 0x7FFFFFFF
	return (float(_noise_state) / 1073741824.0) - 1.0


func _pack_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var n: int = samples.size()
	var data: PackedByteArray = PackedByteArray()
	data.resize(n * 2)
	for i: int in range(n):
		var s: float = clampf(samples[i], -0.95, 0.95)
		var v: int = int(roundf(s * 32767.0))
		data.encode_s16(i * 2, v)
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = n
	return wav


func _make_industrial_drone(dur: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	var lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		var sec: float = float(i) / float(MIX_RATE)
		lp = lp * 0.97 + _next_noise() * 0.03
		var breathe: float = 0.78 + 0.22 * sin(t * TAU)
		var s: float = (sin(TAU * 55.0 * sec) * 0.35 + sin(TAU * 82.5 * sec) * 0.22 + lp * 1.4) * breathe
		buf[i] = s * amp
	return _pack_wav(buf, true)


func _make_paper_whoosh(dur: float, amp: float, dir_sign: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	var lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		var alpha: float = 0.14 + 0.35 * (t if dir_sign > 0.0 else (1.0 - t))
		lp = lp * (1.0 - alpha) + _next_noise() * alpha
		var env: float = sin(t * PI)
		buf[i] = lp * env * amp
	return _pack_wav(buf)


func _make_tone_sweep(dur: float, f0: float, f1: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	var phase: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		var freq: float = lerpf(f0, f1, t)
		phase += TAU * freq / float(MIX_RATE)
		var env: float = exp(-5.0 * t) * minf(1.0, float(i) / 48.0)
		var tone: float = sin(phase) * (1.0 - noise_mix) + _next_noise() * noise_mix
		buf[i] = tone * env * amp
	return _pack_wav(buf)


func _make_chord_sweep(dur: float, a0: float, a1: float, b0: float, b1: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	var pa: float = 0.0
	var pb: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		pa += TAU * lerpf(a0, a1, t) / float(MIX_RATE)
		pb += TAU * lerpf(b0, b1, t) / float(MIX_RATE)
		var env: float = exp(-3.5 * t) * minf(1.0, float(i) / 60.0)
		buf[i] = (sin(pa) * 0.55 + sin(pb) * 0.45) * env * amp
	return _pack_wav(buf)


func _make_metallic_clank(dur: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(n)
		var sec: float = float(i) / float(MIX_RATE)
		var env: float = exp(-8.0 * t)
		var s: float = sin(TAU * 185.0 * sec) * 0.45 + sin(TAU * 437.0 * sec) * 0.30 + _next_noise() * exp(-16.0 * t) * 0.65
		buf[i] = s * env * amp
	return _pack_wav(buf)


func _make_noise_boom(dur: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	var lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		var sec: float = float(i) / float(MIX_RATE)
		lp = lp * 0.78 + _next_noise() * 0.22
		var sub: float = sin(TAU * lerpf(110.0, 28.0, t) * sec) * 0.55
		var env: float = exp(-3.8 * t) * minf(1.0, float(i) / 36.0)
		buf[i] = (lp * 0.85 + sub) * env * amp
	return _pack_wav(buf)


func _make_overdrive_siren(dur: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(roundf(dur * float(MIX_RATE))))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	var phase: float = 0.0
	var phase2: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		var f: float = 180.0 + sin(t * TAU * 3.0) * 65.0 + t * 520.0
		phase += TAU * f / float(MIX_RATE)
		phase2 += TAU * (f * 0.5) / float(MIX_RATE)
		var env: float = (1.0 - t * 0.65) * minf(1.0, float(i) / 80.0)
		var s: float = (sin(phase) * 0.5 + sin(phase2) * 0.35 + _next_noise() * 0.22)
		buf[i] = s * env * amp
	return _pack_wav(buf)


func _make_arpeggio(notes: Array[float], note_dur: float, amp: float) -> AudioStreamWAV:
	var per: int = maxi(1, int(roundf(note_dur * float(MIX_RATE))))
	var total: int = per * notes.size()
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total)
	for ni: int in range(notes.size()):
		var freq: float = notes[ni]
		for j: int in range(per):
			var idx: int = ni * per + j
			var t: float = float(j) / float(per)
			var sec: float = float(j) / float(MIX_RATE)
			var env: float = exp(-3.5 * t) * minf(1.0, float(j) / 40.0)
			buf[idx] = (sin(TAU * freq * sec) * 0.75 + sin(TAU * freq * 2.0 * sec) * 0.25) * env * amp
	return _pack_wav(buf)
