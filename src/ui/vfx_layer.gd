class_name VfxLayer
extends Control

const Z_LAYER: int = 24
const NUMBER_STAGGER_WINDOW_S: float = 0.35
const NUMBER_STAGGER_RADIUS: float = 72.0
const NUMBER_STAGGER_STEP_Y: float = 28.0

var _rings: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _beams: Array[Dictionary] = []
var _slashes: Array[Dictionary] = []
var _afterimages: Array[Dictionary] = []
var _flashes: Array[Dictionary] = []
var _crit_lines: Array[Dictionary] = []
var _shards: Array[Dictionary] = []
var _dust: Array[Dictionary] = []
var _implosions: Array[Dictionary] = []
var _glints: Array[Dictionary] = []
var _needles: Array[Dictionary] = []
var _scorch_marks: Array[Dictionary] = []
var _hex_ripples: Array[Dictionary] = []
var _cross_slashes: Array[Dictionary] = []
var _vortex_debris: Array[Dictionary] = []

var _hurt_alpha: float = 0.0
var _hurt_heavy: bool = false
var _hurt_reduce_flash: bool = false
var _vignette_tex: GradientTexture2D = null
var _soft_glow_tex: GradientTexture2D = null
var _vbeam_tex: GradientTexture2D = null
var _recent_numbers: Array[Dictionary] = []

var _intro_active: bool = false
var _intro_t: float = 0.0
var _intro_dur: float = 1.05
var _intro_title: String = ""
var _intro_sub: String = ""
var _intro_accent: Color = UiTheme.COL_GOLD
var _intro_is_boss: bool = false

var _aim_active: bool = false
var _aim_start: Vector2 = Vector2.ZERO
var _aim_end: Vector2 = Vector2.ZERO
var _aim_color: Color = UiTheme.COL_TARGET
var _aim_preview: String = ""

var _overdrive_active: bool = false
var _reduce_flash: bool = false
var _anim_t: float = 0.0
var _last_usec: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = Z_LAYER
	_rng.seed = 9001
	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.46, 0.78, 1.0])
	grad.colors = PackedColorArray([
		Color(0.85, 0.06, 0.06, 0.0),
		Color(0.85, 0.06, 0.06, 0.0),
		Color(0.82, 0.05, 0.05, 0.56),
		Color(0.68, 0.02, 0.03, 0.96),
	])
	_vignette_tex = GradientTexture2D.new()
	_vignette_tex.width = 256
	_vignette_tex.height = 144
	_vignette_tex.fill = GradientTexture2D.FILL_RADIAL
	_vignette_tex.fill_from = Vector2(0.5, 0.5)
	_vignette_tex.fill_to = Vector2(1.06, 0.5)
	_vignette_tex.gradient = grad

	var g_soft: Gradient = Gradient.new()
	g_soft.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	g_soft.offsets = PackedFloat32Array([0.0, 0.30, 0.65, 1.0])
	g_soft.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.58),
		Color(1.0, 1.0, 1.0, 0.16),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	_soft_glow_tex = GradientTexture2D.new()
	_soft_glow_tex.width = 128
	_soft_glow_tex.height = 128
	_soft_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	_soft_glow_tex.fill_from = Vector2(0.5, 0.5)
	_soft_glow_tex.fill_to = Vector2(0.5, 0.0)
	_soft_glow_tex.gradient = g_soft

	var g_vbeam: Gradient = Gradient.new()
	g_vbeam.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	g_vbeam.offsets = PackedFloat32Array([0.0, 0.22, 0.50, 0.78, 1.0])
	g_vbeam.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 0.85),
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.85),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	_vbeam_tex = GradientTexture2D.new()
	_vbeam_tex.width = 16
	_vbeam_tex.height = 128
	_vbeam_tex.fill = GradientTexture2D.FILL_LINEAR
	_vbeam_tex.fill_from = Vector2(0.5, 0.0)
	_vbeam_tex.fill_to = Vector2(0.5, 1.0)
	_vbeam_tex.gradient = g_vbeam


func is_intro_active() -> bool:
	return _intro_active


func get_active_vfx_count() -> int:
	return (
		_rings.size() + _sparks.size() + _beams.size() + _slashes.size()
		+ _afterimages.size() + _flashes.size() + _crit_lines.size()
		+ _shards.size() + _dust.size() + _implosions.size()
		+ _glints.size() + _needles.size() + _scorch_marks.size()
		+ _hex_ripples.size() + _cross_slashes.size() + _vortex_debris.size()
	)


func clear_transient() -> void:
	_rings.clear()
	_sparks.clear()
	_beams.clear()
	_slashes.clear()
	_afterimages.clear()
	_flashes.clear()
	_crit_lines.clear()
	_shards.clear()
	_dust.clear()
	_implosions.clear()
	_glints.clear()
	_needles.clear()
	_scorch_marks.clear()
	_hex_ripples.clear()
	_cross_slashes.clear()
	_vortex_debris.clear()
	_recent_numbers.clear()
	_hurt_alpha = 0.0
	_intro_active = false
	_aim_active = false
	_aim_preview = ""
	_overdrive_active = false
	for ch: Node in get_children():
		ch.queue_free()
	queue_redraw()


func _ready() -> void:
	_last_usec = Time.get_ticks_usec()


func set_overdrive_visual(active: bool, reduce_flash: bool) -> void:
	_overdrive_active = active
	_reduce_flash = reduce_flash
	queue_redraw()


func set_aim_arrow(active: bool, start_global: Vector2, end_global: Vector2, color: Color, preview_text: String = "") -> void:
	_aim_active = active
	_aim_start = start_global - global_position
	_aim_end = end_global - global_position
	_aim_color = color
	_aim_preview = preview_text
	queue_redraw()


func play_intro_overlay(title: String, subtitle: String, accent: Color, is_boss: bool) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	_intro_active = true
	_intro_t = 0.0
	_intro_dur = 1.05 if is_boss else 0.78
	_intro_title = title
	_intro_sub = subtitle
	_intro_accent = accent
	_intro_is_boss = is_boss
	queue_redraw()


func spawn_player_hurt_vignette(heavy: bool, reduce_flash: bool) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	_hurt_alpha = 1.0 if heavy else 0.72
	_hurt_heavy = heavy
	_hurt_reduce_flash = reduce_flash
	queue_redraw()


func spawn_ring(global_pos: Vector2, max_radius: float, color: Color, duration: float = 0.36) -> void:
	if not is_inside_tree():
		return
	_rings.append({
		"pos": global_pos - global_position,
		"max_r": max_radius,
		"color": color,
		"t": 0.0,
		"dur": maxf(0.08, duration),
	})
	queue_redraw()


func spawn_impact_flash(global_pos: Vector2, radius: float, color: Color, duration: float = 0.14) -> void:
	if not is_inside_tree():
		return
	_flashes.append({
		"pos": global_pos - global_position,
		"r": radius,
		"color": color,
		"t": 0.0,
		"dur": maxf(0.06, duration),
	})
	queue_redraw()


func spawn_slash(global_pos: Vector2, angle_rad: float, radius: float, color: Color, heavy: bool = false) -> void:
	if not is_inside_tree():
		return
	_slashes.append({
		"pos": global_pos - global_position,
		"angle": angle_rad,
		"radius": radius,
		"color": color,
		"heavy": heavy,
		"t": 0.0,
		"dur": 0.28 if heavy else 0.21,
	})
	spawn_impact_flash(global_pos, radius * 0.55, color, 0.12)
	queue_redraw()


func spawn_kinetic_pierce(from_global: Vector2, to_global: Vector2, heavy: bool = false) -> void:
	if not is_inside_tree():
		return
	var a: Vector2 = from_global - global_position
	var b: Vector2 = to_global - global_position
	var dir: Vector2 = (b - a).normalized()
	if dir.length_squared() < 0.01:
		dir = Vector2.RIGHT
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var count: int = 5 if heavy else 3
	for i: int in range(count):
		var spread: float = (float(i) - float(count - 1) * 0.5) * (15.0 if heavy else 10.0)
		_needles.append({
			"a": a + perp * spread * 0.30,
			"b": b + dir * (58.0 if heavy else 34.0) + perp * spread,
			"color": Color(0.45, 1.38, 2.0),
			"t": 0.0,
			"dur": 0.24 if heavy else 0.17,
			"w": 7.6 if (heavy and i == 2) else 4.2,
		})
	# Armor-piercing shock rings + velocity-decayed metallic shrapnel sparks
	spawn_ring(to_global, 118.0 if heavy else 82.0, Color(0.50, 1.32, 1.95), 0.30 if heavy else 0.22)
	spawn_ring(to_global, 72.0 if heavy else 48.0, Color(1.45, 1.78, 2.0), 0.18)
	spawn_impact_flash(to_global, 60.0 if heavy else 40.0, UiTheme.COL_KINETIC, 0.15)
	spawn_burst(to_global, 28 if heavy else 16, Color(0.70, 1.42, 2.0), 460.0, dir)
	queue_redraw()


func spawn_thermal_blast(from_global: Vector2, to_global: Vector2, heavy: bool = false) -> void:
	if not is_inside_tree():
		return
	var lp: Vector2 = to_global - global_position
	var col: Color = UiTheme.COL_THERMAL
	spawn_beam(from_global, to_global, Color(1.85, 0.72, 0.20), 0.22 if heavy else 0.16)
	spawn_impact_flash(to_global, 96.0 if heavy else 66.0, Color(2.0, 0.85, 0.24), 0.22 if heavy else 0.16)
	# Radial heatwave expansion rings
	spawn_ring(to_global, 146.0 if heavy else 104.0, Color(1.95, 0.62, 0.16), 0.38 if heavy else 0.28)
	spawn_ring(to_global, 94.0 if heavy else 64.0, Color(2.0, 1.32, 0.38), 0.24)
	# Transient scorch decal on target zone
	_scorch_marks.append({
		"pos": lp + Vector2(0.0, 18.0),
		"r": 76.0 if heavy else 54.0,
		"t": 0.0,
		"dur": 0.85 if heavy else 0.60,
	})
	# Rising incandescent ember sparks
	var n_embers: int = 24 if heavy else 14
	for i: int in range(n_embers):
		var ang: float = _rng.randf_range(-PI * 0.90, -PI * 0.10)
		var spd: float = _rng.randf_range(95.0, 320.0 if heavy else 230.0)
		_shards.append({
			"pos": lp + Vector2(_rng.randf_range(-26.0, 26.0), _rng.randf_range(-20.0, 24.0)),
			"vel": Vector2(cos(ang) * spd * 0.75, sin(ang) * spd),
			"rot": _rng.randf_range(0.0, TAU),
			"vrot": _rng.randf_range(-7.0, 7.0),
			"sz": _rng.randf_range(4.2, 9.5 if heavy else 7.2),
			"color": Color(2.0, 0.68, 0.16) if (i % 2 == 0) else Color(2.0, 1.45, 0.42),
			"t": 0.0,
			"dur": _rng.randf_range(0.38, 0.76),
			"kind": "ember",
		})
	spawn_burst(to_global, 22 if heavy else 12, col, 360.0, Vector2(0.4, -0.8))
	queue_redraw()


func spawn_gravity_implosion(global_pos: Vector2, radius: float = 112.0, heavy: bool = false) -> void:
	if not is_inside_tree():
		return
	var lp: Vector2 = global_pos - global_position
	var max_r: float = radius * (1.24 if heavy else 1.0)
	_implosions.append({
		"pos": lp,
		"max_r": max_r,
		"heavy": heavy,
		"t": 0.0,
		"dur": 0.40 if heavy else 0.30,
	})
	# Orbiting star-track debris pulled inward toward singularity core
	var n_orb: int = 16 if heavy else 10
	for i: int in range(n_orb):
		_vortex_debris.append({
			"center": lp,
			"angle": float(i) * TAU / float(n_orb) + _rng.randf_range(-0.18, 0.18),
			"r0": max_r * _rng.randf_range(0.72, 1.18),
			"v_ang": _rng.randf_range(5.2, 8.8),
			"sz": _rng.randf_range(3.0, 6.2),
			"color": Color(0.88, 0.56, 2.0) if (i % 2 == 0) else Color(1.45, 1.15, 2.0),
			"t": 0.0,
			"dur": 0.38 if heavy else 0.28,
		})
	spawn_ring(global_pos, max_r * 1.12, Color(0.65, 0.42, 1.85), 0.34)
	spawn_burst(global_pos, 20 if heavy else 12, UiTheme.COL_GRAVITY, 300.0, Vector2.DOWN)
	queue_redraw()


func spawn_cross_slash(global_pos: Vector2, radius: float = 116.0, color: Color = Color(1.95, 1.42, 0.38)) -> void:
	if not is_inside_tree():
		return
	_cross_slashes.append({
		"pos": global_pos - global_position,
		"r": radius,
		"color": color,
		"t": 0.0,
		"dur": 0.24,
	})
	spawn_impact_flash(global_pos, radius * 0.58, color, 0.14)
	queue_redraw()


func spawn_crit_lines(global_pos: Vector2, radius: float = 126.0, color: Color = UiTheme.COL_GOLD) -> void:
	if not is_inside_tree():
		return
	var angles: Array[float] = []
	var count: int = 10
	for i: int in range(count):
		angles.append(float(i) * TAU / float(count) + _rng.randf_range(-0.14, 0.14))
	_crit_lines.append({
		"pos": global_pos - global_position,
		"r": radius,
		"color": color,
		"angles": angles,
		"t": 0.0,
		"dur": 0.24,
	})
	queue_redraw()


func spawn_shield_ripple(global_pos: Vector2, is_break: bool) -> void:
	if not is_inside_tree():
		return
	var lp: Vector2 = global_pos - global_position
	var col: Color = Color(0.45, 1.38, 2.0)
	_hex_ripples.append({
		"pos": lp,
		"max_r": 96.0 if is_break else 72.0,
		"is_break": is_break,
		"color": col,
		"t": 0.0,
		"dur": 0.36 if is_break else 0.28,
	})
	spawn_ring(global_pos, 122.0 if is_break else 84.0, col, 0.36 if is_break else 0.24)
	if is_break:
		spawn_impact_flash(global_pos, 78.0, col, 0.18)
		for i: int in range(18):
			var ang: float = float(i) * TAU / 18.0 + _rng.randf_range(-0.18, 0.18)
			var spd: float = _rng.randf_range(175.0, 420.0)
			_shards.append({
				"pos": lp + Vector2(cos(ang) * 26.0, sin(ang) * 32.0),
				"vel": Vector2(cos(ang) * spd, sin(ang) * spd - 95.0),
				"rot": _rng.randf_range(0.0, TAU),
				"vrot": _rng.randf_range(-10.0, 10.0),
				"sz": _rng.randf_range(7.5, 15.0),
				"color": Color(0.55, 1.42, 2.0) if (i % 3 != 0) else Color(1.85, 1.92, 2.0),
				"t": 0.0,
				"dur": _rng.randf_range(0.48, 0.76),
				"kind": "hex",
			})
	queue_redraw()


func spawn_dust_puff(global_pos: Vector2, dir_x: float = 0.0, count: int = 8) -> void:
	if not is_inside_tree():
		return
	var lp: Vector2 = global_pos - global_position
	for _i: int in range(count):
		var vx: float = dir_x * _rng.randf_range(55.0, 160.0) + _rng.randf_range(-85.0, 85.0)
		var vy: float = -_rng.randf_range(8.0, 32.0)
		_dust.append({
			"pos": lp + Vector2(_rng.randf_range(-34.0, 34.0), _rng.randf_range(-5.0, 4.0)),
			"vel": Vector2(vx, vy),
			"sz": _rng.randf_range(7.0, 15.0),
			"color": Color(0.68, 0.58, 0.46, 0.24),
			"t": 0.0,
			"dur": _rng.randf_range(0.32, 0.56),
		})
	queue_redraw()


func spawn_telegraph_glint(global_pos: Vector2, color: Color = Color(1.9, 0.28, 0.22)) -> void:
	if not is_inside_tree():
		return
	_glints.append({
		"pos": global_pos - global_position,
		"color": color,
		"t": 0.0,
		"dur": 0.24,
	})
	queue_redraw()


func spawn_death_shatter(global_pos: Vector2, color: Color, is_boss: bool = false) -> void:
	if not is_inside_tree():
		return
	var lp: Vector2 = global_pos - global_position
	var n: int = 34 if is_boss else 20
	for i: int in range(n):
		var ang: float = _rng.randf_range(-PI * 0.92, -PI * 0.08)
		var spd: float = _rng.randf_range(90.0, 340.0 if is_boss else 250.0)
		var is_ember: bool = (i % 3 != 0)
		_shards.append({
			"pos": lp + Vector2(_rng.randf_range(-38.0, 38.0), _rng.randf_range(-52.0, 46.0)),
			"vel": Vector2(cos(ang) * spd * 0.72, sin(ang) * spd),
			"rot": _rng.randf_range(0.0, TAU),
			"vrot": _rng.randf_range(-8.0, 8.0),
			"sz": _rng.randf_range(5.0, 12.0 if is_boss else 9.0),
			"color": (Color(1.95, 0.65, 0.16) if (i % 2 == 0) else Color(1.95, 1.32, 0.38)) if is_ember else color.darkened(0.55),
			"t": 0.0,
			"dur": _rng.randf_range(0.45, 0.92 if is_boss else 0.72),
			"kind": "ember" if is_ember else "ash",
		})
	spawn_ring(global_pos, 190.0 if is_boss else 128.0, Color(1.85, 0.65, 0.18), 0.50 if is_boss else 0.36)
	spawn_impact_flash(global_pos, 108.0 if is_boss else 70.0, Color(1.9, 1.15, 0.35), 0.24)
	queue_redraw()


func spawn_afterimage(tex: Texture2D, global_rect: Rect2, color: Color, duration: float = 0.28) -> void:
	if not is_inside_tree() or tex == null:
		return
	var local_rect: Rect2 = Rect2(global_rect.position - global_position, global_rect.size)
	_afterimages.append({
		"tex": tex,
		"rect": local_rect,
		"color": color,
		"t": 0.0,
		"dur": maxf(0.10, duration),
	})
	queue_redraw()


func spawn_burst(global_pos: Vector2, count: int, color: Color, speed: float = 280.0, bias_dir: Vector2 = Vector2.ZERO) -> void:
	if not is_inside_tree():
		return
	var local_p: Vector2 = global_pos - global_position
	var n: int = mini(48, maxi(6, count))
	for _i: int in range(n):
		var ang: float = _rng.randf_range(0.0, TAU)
		var dir: Vector2 = Vector2(cos(ang), sin(ang))
		if bias_dir.length_squared() > 0.01:
			dir = (dir * 0.65 + bias_dir.normalized() * 0.85).normalized()
		var spd: float = _rng.randf_range(speed * 0.42, speed * 1.28)
		_sparks.append({
			"pos": local_p,
			"vel": dir * spd,
			"color": color,
			"t": 0.0,
			"dur": _rng.randf_range(0.26, 0.54),
			"sz": _rng.randf_range(2.2, 4.8),
		})
	queue_redraw()


func spawn_beam(from_global: Vector2, to_global: Vector2, color: Color, duration: float = 0.22) -> void:
	if not is_inside_tree():
		return
	var a: Vector2 = from_global - global_position
	var b: Vector2 = to_global - global_position
	var pts: PackedVector2Array = PackedVector2Array()
	var segs: int = 8
	var diff: Vector2 = b - a
	var perp: Vector2 = Vector2(-diff.y, diff.x).normalized()
	for i: int in range(segs + 1):
		var u: float = float(i) / float(segs)
		var p: Vector2 = a.lerp(b, u)
		if i > 0 and i < segs:
			p += perp * _rng.randf_range(-16.0, 16.0)
		pts.append(p)
	_beams.append({
		"a": a,
		"b": b,
		"pts": pts,
		"color": color,
		"t": 0.0,
		"dur": maxf(0.08, duration),
	})
	spawn_impact_flash(from_global, 32.0, color, 0.12)
	spawn_impact_flash(to_global, 48.0, color, 0.16)
	queue_redraw()


func allocate_number_stagger_offset(local_pos: Vector2, now_s: float = -1.0) -> Vector2:
	var t_now: float = now_s if now_s >= 0.0 else (float(Time.get_ticks_msec()) / 1000.0)
	var kept: Array[Dictionary] = []
	var used_slots: Dictionary[int, bool] = {}
	for entry: Dictionary in _recent_numbers:
		if t_now - float(entry["time_s"]) <= NUMBER_STAGGER_WINDOW_S:
			kept.append(entry)
			var epos: Vector2 = entry["pos"] as Vector2
			if epos.distance_to(local_pos) <= NUMBER_STAGGER_RADIUS:
				used_slots[int(entry["slot"])] = true
	_recent_numbers = kept
	var slot: int = 0
	while used_slots.has(slot):
		slot += 1
	_recent_numbers.append({ "pos": local_pos, "time_s": t_now, "slot": slot })
	var x_alt: float = 0.0 if slot == 0 else (14.0 if (slot % 2 == 1) else -14.0)
	return Vector2(x_alt, -float(slot) * NUMBER_STAGGER_STEP_Y)


func spawn_number(global_pos: Vector2, text: String, color: Color, scale_mult: float = 1.0) -> void:
	if not is_inside_tree():
		return
	var local_anchor: Vector2 = global_pos - global_position
	var stagger: Vector2 = allocate_number_stagger_offset(local_anchor)
	if DisplayServer.get_name() == "headless":
		return
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var fsz: int = int(roundf(25.0 * clampf(scale_mult, 0.78, 1.85)))
	lbl.add_theme_font_size_override("font_size", fsz)
	lbl.add_theme_color_override("font_color", color.lerp(Color.WHITE, 0.18))
	lbl.add_theme_color_override("font_outline_color", Color("#05060A"))
	lbl.add_theme_constant_override("outline_size", 8)
	lbl.size = Vector2(240.0, 44.0)
	var jitter_x: float = _rng.randf_range(-10.0, 10.0) if stagger.y < -1.0 else _rng.randf_range(-18.0, 18.0)
	var base_p: Vector2 = local_anchor + stagger + Vector2(-120.0 + jitter_x, -38.0)
	lbl.position = base_p
	lbl.pivot_offset_ratio = Vector2(0.5, 0.5)
	lbl.scale = Vector2(0.35, 0.35)
	lbl.rotation_degrees = _rng.randf_range(-6.0, 6.0)
	add_child(lbl)

	var drift_x: float = _rng.randf_range(-24.0, 24.0)
	var tw: Tween = lbl.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(lbl, "scale", Vector2(1.42, 1.42), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "position", base_p + Vector2(drift_x, -68.0), 0.74).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "rotation_degrees", lbl.rotation_degrees * 0.2, 0.45)

	var tw_seq: Tween = lbl.create_tween()
	tw_seq.set_ignore_time_scale(true)
	tw_seq.tween_interval(0.10)
	tw_seq.tween_property(lbl, "scale", Vector2(1.0, 1.0), 0.14).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw_seq.tween_interval(0.28)
	tw_seq.tween_property(lbl, "modulate:a", 0.0, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw_seq.tween_callback(lbl.queue_free)


func spawn_card_launch(from_global: Vector2, to_global: Vector2, color: Color) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	spawn_beam(from_global, to_global, color, 0.20)
	spawn_burst(to_global, 16, color, 260.0)


func show_phase_banner(text: String, accent: Color) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var banner: PanelContainer = PanelContainer.new()
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.05, 0.06, 0.10, 0.92), accent, 2, 4, 24, 6))
	var lbl: Label = Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", accent.lerp(Color.WHITE, 0.35))
	lbl.add_theme_color_override("font_outline_color", Color("#05070A"))
	lbl.add_theme_constant_override("outline_size", 4)
	banner.add_child(lbl)
	add_child(banner)

	var bw: float = clampf(float(text.length()) * 22.0 + 72.0, 220.0, 560.0)
	var bx: float = (size.x - bw) * 0.5
	var by: float = 76.0
	banner.position = Vector2(bx, by - 14.0)
	banner.size = Vector2(bw, 40.0)
	banner.modulate = Color(1.0, 1.0, 1.0, 0.0)

	var tw: Tween = banner.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(banner, "modulate:a", 1.0, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(banner, "position:y", by, 0.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var tw2: Tween = banner.create_tween()
	tw2.set_ignore_time_scale(true)
	tw2.tween_interval(0.60)
	tw2.tween_property(banner, "modulate:a", 0.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw2.tween_callback(banner.queue_free)


func _tick_list(arr: Array[Dictionary], dt: float) -> bool:
	var any: bool = false
	var idx: int = arr.size() - 1
	while idx >= 0:
		var item: Dictionary = arr[idx]
		var nt: float = float(item["t"]) + dt
		if nt >= float(item["dur"]):
			arr.remove_at(idx)
		else:
			item["t"] = nt
		any = true
		idx -= 1
	return any


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	var dt: float = clampf(float(now - _last_usec) / 1000000.0, 0.0, 0.05)
	_last_usec = now
	_anim_t += dt

	var dirty: bool = _aim_active or _overdrive_active
	for arr: Array[Dictionary] in [_rings, _beams, _slashes, _afterimages, _flashes, _crit_lines, _implosions, _glints, _needles, _scorch_marks, _hex_ripples, _cross_slashes, _vortex_debris]:
		if _tick_list(arr, dt):
			dirty = true

	if _hurt_alpha > 0.001:
		_hurt_alpha = maxf(0.0, _hurt_alpha - dt * (2.6 if _hurt_heavy else 3.2))
		dirty = true

	if _intro_active:
		_intro_t += dt
		if _intro_t >= _intro_dur:
			_intro_active = false
		dirty = true

	var j: int = _sparks.size() - 1
	while j >= 0:
		var s: Dictionary = _sparks[j]
		var st: float = float(s["t"]) + dt
		if st >= float(s["dur"]):
			_sparks.remove_at(j)
		else:
			s["t"] = st
			var vel: Vector2 = (s["vel"] as Vector2) * 0.94
			vel.y += 420.0 * dt
			s["vel"] = vel
			s["pos"] = (s["pos"] as Vector2) + vel * dt
		dirty = true
		j -= 1

	var sh_i: int = _shards.size() - 1
	while sh_i >= 0:
		var sh: Dictionary = _shards[sh_i]
		var sht: float = float(sh["t"]) + dt
		if sht >= float(sh["dur"]):
			_shards.remove_at(sh_i)
		else:
			sh["t"] = sht
			var sv: Vector2 = sh["vel"] as Vector2
			if str(sh["kind"]) == "ember":
				sv.y -= 120.0 * dt
				sv *= 0.96
			else:
				sv.y += 560.0 * dt
				sv *= 0.97
			sh["vel"] = sv
			sh["pos"] = (sh["pos"] as Vector2) + sv * dt
			sh["rot"] = float(sh["rot"]) + float(sh["vrot"]) * dt
		dirty = true
		sh_i -= 1

	var d_i: int = _dust.size() - 1
	while d_i >= 0:
		var dp: Dictionary = _dust[d_i]
		var dpt: float = float(dp["t"]) + dt
		if dpt >= float(dp["dur"]):
			_dust.remove_at(d_i)
		else:
			dp["t"] = dpt
			dp["vel"] = (dp["vel"] as Vector2) * 0.92
			dp["pos"] = (dp["pos"] as Vector2) + (dp["vel"] as Vector2) * dt
		dirty = true
		d_i -= 1

	if dirty:
		queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y

	# 1. Ghost afterimages from lunges & entry dashes
	for ai: Dictionary in _afterimages:
		var frac: float = float(ai["t"]) / float(ai["dur"])
		var alpha: float = (1.0 - frac) * 0.44
		var col: Color = ai["color"] as Color
		var tex: Texture2D = ai["tex"] as Texture2D
		var r: Rect2 = ai["rect"] as Rect2
		draw_texture_rect(tex, r, false, Color(col.r * 1.4, col.g * 1.4, col.b * 1.4, alpha))

	# 2. Grounded wispy steel-foundry floor dust streaks
	for dp: Dictionary in _dust:
		var frac: float = float(dp["t"]) / float(dp["dur"])
		var alpha: float = (1.0 - frac) * (1.0 - frac) * 0.22
		var col: Color = dp["color"] as Color
		var rad: float = float(dp["sz"]) * (0.90 + frac * 1.45)
		var pos_d: Vector2 = dp["pos"] as Vector2
		draw_set_transform(pos_d, 0.0, Vector2(1.85, 0.42))
		draw_circle(Vector2.ZERO, rad, Color(col.r, col.g, col.b, alpha * 0.65))
		draw_circle(Vector2.ZERO, rad * 0.56, Color(col.r * 1.15, col.g * 1.1, col.b, alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 3. Overdrive crimson-gold border
	if _overdrive_active:
		var pulse: float = 0.55 if _reduce_flash else (0.50 + 0.35 * sin(_anim_t * 4.8))
		var edge_col: Color = Color(1.35, 0.20, 0.14, 0.24 * pulse)
		var gold_col: Color = Color(1.45, 0.85, 0.20, 0.16 * pulse)
		draw_rect(Rect2(0.0, 0.0, w, 10.0), edge_col)
		draw_rect(Rect2(0.0, h - 10.0, w, 10.0), edge_col)
		draw_rect(Rect2(0.0, 0.0, 10.0, h), edge_col)
		draw_rect(Rect2(w - 10.0, 0.0, 10.0, h), edge_col)
		draw_rect(Rect2(2.0, 2.0, w - 4.0, h - 4.0), gold_col, false, 2.5)

	# 3b. Thermal scorch decals (smooth radial gradient, zero banding)
	for sc: Dictionary in _scorch_marks:
		var frac: float = float(sc["t"]) / float(sc["dur"])
		var alpha: float = (1.0 - frac) * (1.0 - frac)
		var pos_sc: Vector2 = sc["pos"] as Vector2
		var r_sc: float = float(sc["r"])
		if _soft_glow_tex != null:
			var sr: Rect2 = Rect2(pos_sc - Vector2(r_sc, r_sc * 0.42), Vector2(r_sc * 2.0, r_sc * 0.84))
			draw_texture_rect(_soft_glow_tex, sr, false, Color(0.10, 0.04, 0.02, alpha * 0.62))
			var er: Rect2 = Rect2(pos_sc - Vector2(r_sc * 0.65, r_sc * 0.26), Vector2(r_sc * 1.30, r_sc * 0.52))
			draw_texture_rect(_soft_glow_tex, er, false, Color(1.85, 0.52, 0.12, alpha * 0.48))

	# 4. Impact flashes (smooth radial core)
	for fl: Dictionary in _flashes:
		var frac: float = float(fl["t"]) / float(fl["dur"])
		var alpha: float = 1.0 - frac
		var pos: Vector2 = fl["pos"] as Vector2
		var rad: float = float(fl["r"]) * (0.65 + frac * 0.85)
		var col: Color = fl["color"] as Color
		if _soft_glow_tex != null:
			draw_texture_rect(_soft_glow_tex, Rect2(pos - Vector2(rad, rad), Vector2(rad * 2.0, rad * 2.0)), false, Color(col.r * 1.5, col.g * 1.5, col.b * 1.5, alpha * 0.52))
		else:
			draw_circle(pos, rad, Color(col.r * 1.5, col.g * 1.5, col.b * 1.5, alpha * 0.38))
		draw_circle(pos, rad * 0.34, Color(1.95, 1.82, 1.55, alpha * 0.90))

	# 5. Kinetic pierce rail needles
	for nd: Dictionary in _needles:
		var frac: float = float(nd["t"]) / float(nd["dur"])
		var alpha: float = 1.0 - frac
		var col: Color = nd["color"] as Color
		var width: float = float(nd["w"]) * (1.0 - frac * 0.65)
		draw_line(nd["a"] as Vector2, nd["b"] as Vector2, Color(col.r, col.g, col.b, alpha * 0.82), width * 2.1, true)
		draw_line(nd["a"] as Vector2, nd["b"] as Vector2, Color(2.0, 2.0, 2.0, alpha), width * 0.72, true)

	# 6. Crackling elemental beams
	for b: Dictionary in _beams:
		var frac: float = float(b["t"]) / float(b["dur"])
		var alpha: float = 1.0 - frac
		var col: Color = b["color"] as Color
		draw_line(b["a"] as Vector2, b["b"] as Vector2, Color(col.r * 1.4, col.g * 1.4, col.b * 1.4, alpha * 0.48), 18.0 * alpha, true)
		var pts: PackedVector2Array = b["pts"] as PackedVector2Array
		draw_polyline(pts, Color(col.r * 1.6, col.g * 1.6, col.b * 1.6, alpha * 0.90), 6.0 * alpha, true)
		draw_polyline(pts, Color(2.0, 1.95, 1.85, alpha), 2.5 * alpha, true)

	# 7. Gravity implosion vortex + orbiting star-track debris
	for imp: Dictionary in _implosions:
		var frac: float = float(imp["t"]) / float(imp["dur"])
		var pos: Vector2 = imp["pos"] as Vector2
		var mr: float = float(imp["max_r"])
		var alpha: float = 1.0 - frac * frac
		if _soft_glow_tex != null:
			var vr: float = mr * (1.15 - frac * 0.45)
			draw_texture_rect(_soft_glow_tex, Rect2(pos - Vector2(vr, vr), Vector2(vr * 2.0, vr * 2.0)), false, Color(0.46, 0.22, 0.92, alpha * 0.48))
		if frac < 0.58:
			var shrink: float = 1.0 - (frac / 0.58)
			var rr: float = lerpf(14.0, mr, shrink * shrink)
			draw_circle(pos, rr * 0.48, Color(0.06, 0.02, 0.14, 0.68 * alpha))
			draw_arc(pos, rr, 0.0, TAU, 36, Color(0.95, 0.58, 1.95, 0.92 * alpha), 4.6, true)
			draw_arc(pos, rr * 0.72, frac * 9.0, frac * 9.0 + PI * 1.3, 24, Color(1.45, 1.05, 2.0, 0.86 * alpha), 2.8, true)
		else:
			var snap_t: float = (frac - 0.58) / 0.42
			var bar_h: float = mr * (1.55 + snap_t * 0.45)
			var bar_w: float = maxf(2.0, (24.0 if bool(imp["heavy"]) else 16.0) * (1.0 - snap_t))
			var beam_r: Rect2 = Rect2(pos.x - bar_w * 0.5, pos.y - bar_h * 0.65, bar_w, bar_h * 1.30)
			if _vbeam_tex != null:
				var outer_r: Rect2 = Rect2(pos.x - bar_w * 1.35, beam_r.position.y - 12.0, bar_w * 2.70, beam_r.size.y + 24.0)
				draw_texture_rect(_vbeam_tex, outer_r, false, Color(0.88, 0.45, 1.85, alpha * 0.42))
				draw_texture_rect(_vbeam_tex, beam_r, false, Color(1.55, 0.88, 2.0, alpha * 0.88))
				var core_r: Rect2 = Rect2(pos.x - bar_w * 0.22, beam_r.position.y + 10.0, maxf(1.5, bar_w * 0.44), maxf(8.0, beam_r.size.y - 20.0))
				draw_texture_rect(_vbeam_tex, core_r, false, Color(2.0, 1.92, 2.0, alpha * 0.92))
			else:
				draw_rect(beam_r, Color(1.55, 0.88, 2.0, alpha * 0.88))
			draw_arc(pos, mr * (0.38 + snap_t * 0.90), 0.0, TAU, 36, Color(1.15, 0.55, 1.95, alpha * 0.82), 3.6 * (1.0 - snap_t), true)

	for vd: Dictionary in _vortex_debris:
		var frac: float = float(vd["t"]) / float(vd["dur"])
		var alpha: float = (1.0 - frac * frac)
		var c_vd: Vector2 = vd["center"] as Vector2
		var ang: float = float(vd["angle"]) + float(vd["v_ang"]) * float(vd["t"])
		var rr_vd: float = float(vd["r0"]) * (1.0 - frac * 0.88)
		var p_now: Vector2 = c_vd + Vector2(cos(ang) * rr_vd, sin(ang) * rr_vd * 0.78)
		var p_prev: Vector2 = c_vd + Vector2(cos(ang - 0.35) * (rr_vd + 8.0), sin(ang - 0.35) * (rr_vd + 8.0) * 0.78)
		var col_vd: Color = vd["color"] as Color
		draw_line(p_prev, p_now, Color(col_vd.r, col_vd.g, col_vd.b, alpha * 0.88), float(vd["sz"]) * 0.65, true)
		draw_circle(p_now, float(vd["sz"]) * 0.42, Color(1.9, 1.75, 2.0, alpha))

	# 7b. Hexagonal honeycomb shield ripple (cool-cyan energy lattice)
	for hr: Dictionary in _hex_ripples:
		var frac: float = float(hr["t"]) / float(hr["dur"])
		var alpha: float = (1.0 - frac) * (1.0 - frac * 0.35)
		var pos_h: Vector2 = hr["pos"] as Vector2
		var col_h: Color = hr["color"] as Color
		var is_brk: bool = bool(hr["is_break"])
		var cell_r: float = lerpf(15.0, 26.0 if is_brk else 21.0, frac)
		var spread_k: float = 1.0 + (frac * 0.65 if is_brk else frac * 0.22)
		var offsets: Array[Vector2] = [
			Vector2.ZERO,
			Vector2(cell_r * 1.65, 0.0), Vector2(-cell_r * 1.65, 0.0),
			Vector2(cell_r * 0.82, -cell_r * 1.42), Vector2(-cell_r * 0.82, -cell_r * 1.42),
			Vector2(cell_r * 0.82, cell_r * 1.42), Vector2(-cell_r * 0.82, cell_r * 1.42),
		]
		for off_v: Vector2 in offsets:
			var hc: Vector2 = pos_h + off_v * spread_k
			var hpts: PackedVector2Array = PackedVector2Array()
			for hi: int in range(7):
				var ha: float = float(hi % 6) * TAU / 6.0 + PI / 6.0
				hpts.append(hc + Vector2(cos(ha) * cell_r * 0.82, sin(ha) * cell_r * 0.82))
			draw_colored_polygon(hpts.slice(0, 6), Color(col_h.r, col_h.g, col_h.b, alpha * 0.14))
			draw_polyline(hpts, Color(col_h.r * 1.35, col_h.g * 1.35, col_h.b * 1.35, alpha * 0.86), 2.0 if not is_brk else 1.6, true)

	# 7c. Razor cross-slash flash for weak-point & critical hits
	for cs: Dictionary in _cross_slashes:
		var frac: float = float(cs["t"]) / float(cs["dur"])
		var ease_c: float = 1.0 - pow(1.0 - frac, 3.0)
		var alpha: float = 1.0 - frac * frac
		var pos_c: Vector2 = cs["pos"] as Vector2
		var arm: float = float(cs["r"]) * (0.45 + 0.72 * ease_c)
		var col_c: Color = cs["color"] as Color
		var w_c: float = maxf(1.5, 12.0 * (1.0 - frac * 0.78))
		for ang_c: float in [-0.68, 0.68]:
			var dv: Vector2 = Vector2(cos(ang_c), sin(ang_c))
			var pv: Vector2 = Vector2(-dv.y, dv.x)
			var blade: PackedVector2Array = PackedVector2Array([
				pos_c - dv * arm,
				pos_c + pv * w_c,
				pos_c + dv * arm,
				pos_c - pv * w_c,
			])
			draw_colored_polygon(blade, Color(col_c.r, col_c.g, col_c.b, alpha * 0.88))
			var core: PackedVector2Array = PackedVector2Array([
				pos_c - dv * arm * 0.82,
				pos_c + pv * (w_c * 0.36),
				pos_c + dv * arm * 0.82,
				pos_c - pv * (w_c * 0.36),
			])
			draw_colored_polygon(core, Color(2.0, 1.98, 1.90, alpha))

	# 8. Hades tapered crescent slash arcs
	for sl: Dictionary in _slashes:
		var frac: float = float(sl["t"]) / float(sl["dur"])
		var ease_o: float = 1.0 - pow(1.0 - frac, 3.0)
		var alpha: float = 1.0 - frac * frac
		var col: Color = sl["color"] as Color
		var center: Vector2 = sl["pos"] as Vector2
		var ang0: float = float(sl["angle"]) - 1.25
		var ang1: float = ang0 + 2.45 * minf(1.0, ease_o * 1.35)
		var rad: float = float(sl["radius"]) * (0.90 + 0.16 * ease_o)
		var heavy: bool = bool(sl["heavy"])
		var thick: float = (28.0 if heavy else 19.0) * (1.0 - frac * 0.65)
		_draw_crescent_arc(center, rad, ang0, ang1, thick, Color(col.r * 1.5, col.g * 1.5, col.b * 1.5, alpha * 0.88))
		_draw_crescent_arc(center, rad + 2.0, ang0 + 0.08, ang1, thick * 0.42, Color(2.0, 1.9, 1.65, alpha))

	# 9. Weak-point radial golden crit impact lines
	for cl: Dictionary in _crit_lines:
		var frac: float = float(cl["t"]) / float(cl["dur"])
		var alpha: float = 1.0 - frac
		var pos: Vector2 = cl["pos"] as Vector2
		var mr: float = float(cl["r"])
		var col: Color = cl["color"] as Color
		var angles: Array = cl["angles"] as Array
		for a_v: Variant in angles:
			var a: float = float(a_v)
			var dir: Vector2 = Vector2(cos(a), sin(a))
			var perp: Vector2 = Vector2(-dir.y, dir.x)
			var r0: float = mr * (0.28 + frac * 0.35)
			var r1: float = mr * (0.92 + frac * 0.42)
			var w_base: float = 5.5 * (1.0 - frac * 0.7)
			var poly: PackedVector2Array = PackedVector2Array([
				pos + dir * r0 + perp * w_base,
				pos + dir * r1,
				pos + dir * r0 - perp * w_base,
			])
			draw_colored_polygon(poly, Color(col.r * 1.6, col.g * 1.4, col.b * 0.9, alpha * 0.92))

	# 10. Expanding shockwave rings
	for r: Dictionary in _rings:
		var frac: float = float(r["t"]) / float(r["dur"])
		var eased: float = 1.0 - (1.0 - frac) * (1.0 - frac)
		var rad: float = float(r["max_r"]) * eased
		var alpha: float = 1.0 - frac
		var col: Color = r["color"] as Color
		draw_arc(r["pos"] as Vector2, rad, 0.0, TAU, 40, Color(col.r * 1.45, col.g * 1.45, col.b * 1.45, alpha * 0.82), maxf(1.5, 6.5 * alpha), true)
		draw_arc(r["pos"] as Vector2, maxf(1.0, rad * 0.84), 0.0, TAU, 32, Color(1.9, 1.8, 1.6, alpha * 0.42), maxf(1.0, 2.2 * alpha), true)

	# 11. Spinning shield-break hex glass shards & death ash/ember debris
	for sh: Dictionary in _shards:
		var frac: float = float(sh["t"]) / float(sh["dur"])
		var alpha: float = 1.0 - frac
		var pos: Vector2 = sh["pos"] as Vector2
		var rot: float = float(sh["rot"])
		var sz: float = float(sh["sz"]) * (1.0 - frac * 0.35)
		var col: Color = sh["color"] as Color
		if str(sh["kind"]) == "hex":
			var pts: PackedVector2Array = PackedVector2Array()
			for hi: int in range(4):
				var ha: float = rot + float(hi) * PI * 0.5
				pts.append(pos + Vector2(cos(ha) * sz, sin(ha) * sz * 0.55))
			draw_colored_polygon(pts, Color(col.r, col.g, col.b, alpha * 0.88))
			var cl_pts: PackedVector2Array = pts.duplicate(); cl_pts.append(pts[0])
			draw_polyline(cl_pts, Color(2.0, 2.0, 2.0, alpha * 0.9), 1.4, true)
		else:
			draw_circle(pos, sz * 0.55, Color(col.r, col.g, col.b, alpha))

	# 12. Directional velocity sparks
	for s: Dictionary in _sparks:
		var frac: float = float(s["t"]) / float(s["dur"])
		var alpha: float = 1.0 - frac
		var col: Color = s["color"] as Color
		var pos: Vector2 = s["pos"] as Vector2
		var vel: Vector2 = s["vel"] as Vector2
		var tail: Vector2 = pos - vel.normalized() * clampf(vel.length() * 0.055, 5.0, 22.0)
		var w_s: float = maxf(1.2, float(s["sz"]) * (1.0 - frac * 0.55))
		draw_line(tail, pos, Color(col.r * 1.55, col.g * 1.55, col.b * 1.55, alpha), w_s, true)
		draw_circle(pos, w_s * 0.55, Color(2.0, 1.9, 1.7, alpha))

	# 13. Enemy windup crimson lens-flare glint
	for gl: Dictionary in _glints:
		var frac: float = float(gl["t"]) / float(gl["dur"])
		var sc: float = sin(frac * PI)
		var pos: Vector2 = gl["pos"] as Vector2
		var col: Color = gl["color"] as Color
		var arm: float = 34.0 * sc
		draw_line(pos - Vector2(arm, 0.0), pos + Vector2(arm, 0.0), Color(col.r, col.g, col.b, sc), 3.6, true)
		draw_line(pos - Vector2(0.0, arm * 0.72), pos + Vector2(0.0, arm * 0.72), Color(col.r, col.g, col.b, sc), 3.2, true)
		draw_circle(pos, 10.0 * sc, Color(2.0, 1.6, 1.3, sc))

	# 14. Player hurt velvety radial crimson vignette (WCAG-safe fade, respects reduce_flash)
	if _hurt_alpha > 0.01 and _vignette_tex != null:
		var peak_a: float = 0.28 if _hurt_reduce_flash else (0.64 if _hurt_heavy else 0.42)
		var ha: float = _hurt_alpha * peak_a
		draw_texture_rect(_vignette_tex, Rect2(0.0, 0.0, w, h), false, Color(1.18, 0.90, 0.90, ha))

	# 15. Bezier aiming ribbon
	if _aim_active:
		var mid: Vector2 = (_aim_start + _aim_end) * 0.5
		var ctrl: Vector2 = mid + Vector2(0.0, -clampf(absf(_aim_end.x - _aim_start.x) * 0.25 + 80.0, 62.0, 155.0))
		var steps: int = 24
		var prev_p: Vector2 = _aim_start
		for idx: int in range(1, steps + 1):
			var u: float = float(idx) / float(steps)
			var cur_p: Vector2 = _quad_bezier(_aim_start, ctrl, _aim_end, u)
			draw_line(prev_p, cur_p, Color(_aim_color.r * 1.35, _aim_color.g * 1.35, _aim_color.b * 1.35, 0.34), 10.0, true)
			prev_p = cur_p

		var dot_count: int = 12
		var flow: float = fmod(_anim_t * 2.6, 1.0)
		for di: int in range(dot_count):
			var u_dot: float = fmod(float(di) / float(dot_count) + flow * 0.083, 0.96)
			var dp: Vector2 = _quad_bezier(_aim_start, ctrl, _aim_end, u_dot)
			var tang: Vector2 = (_quad_bezier(_aim_start, ctrl, _aim_end, minf(1.0, u_dot + 0.02)) - dp).normalized()
			var prp: Vector2 = Vector2(-tang.y, tang.x)
			draw_polyline(PackedVector2Array([
				dp - tang * 6.0 + prp * 5.0, dp + tang * 4.0, dp - tang * 6.0 - prp * 5.0,
			]), Color(1.6, 1.55, 1.45, 0.90), 2.2, true)

		var rr: float = 16.0 + sin(_anim_t * 8.0) * 3.0
		draw_arc(_aim_end, rr, 0.0, TAU, 24, Color(_aim_color.r * 1.5, _aim_color.g * 1.5, _aim_color.b * 1.5, 0.85), 2.5, true)
		var tangent: Vector2 = (_aim_end - _quad_bezier(_aim_start, ctrl, _aim_end, 0.92)).normalized()
		if tangent.length() < 0.01:
			tangent = Vector2.UP
		var perp: Vector2 = Vector2(-tangent.y, tangent.x)
		var tri: PackedVector2Array = PackedVector2Array([
			_aim_end,
			_aim_end - tangent * 20.0 + perp * 11.0,
			_aim_end - tangent * 20.0 - perp * 11.0,
		])
		draw_colored_polygon(tri, Color(_aim_color.r * 1.35, _aim_color.g * 1.35, _aim_color.b * 1.35, 0.95))
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color.WHITE, 1.8, true)

		if _aim_preview != "" and theme != null and theme.default_font != null:
			var font: Font = theme.default_font
			var fsz: int = 13
			var tsz: Vector2 = font.get_string_size(_aim_preview, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
			var pill_pos: Vector2 = _aim_end + Vector2(-tsz.x * 0.5 - 12.0, -68.0)
			var pill_rect: Rect2 = Rect2(pill_pos, Vector2(tsz.x + 24.0, 26.0))
			draw_rect(pill_rect, Color(0.04, 0.06, 0.10, 0.94))
			draw_rect(pill_rect, _aim_color, false, 2.0)
			draw_string(font, pill_pos + Vector2(12.0, 18.0), _aim_preview, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color("#FFF8EB"))

	# 16. Cinematic opening letterbox bars + encounter slash title ribbon
	if _intro_active:
		var u: float = clampf(_intro_t / maxf(0.1, _intro_dur), 0.0, 1.0)
		var bar_out: float = smoothstep(0.32, 0.92, u)
		var bar_h: float = (44.0 if _intro_is_boss else 34.0) * (1.0 - bar_out)
		if bar_h > 0.5:
			draw_rect(Rect2(0.0, 0.0, w, bar_h), Color(0.02, 0.02, 0.04, 0.95))
			draw_rect(Rect2(0.0, h - bar_h, w, bar_h), Color(0.02, 0.02, 0.04, 0.95))
		var rib_in: float = smoothstep(0.0, 0.18, u)
		var rib_out: float = smoothstep(0.68, 1.0, u)
		var rib_a: float = rib_in * (1.0 - rib_out)
		if rib_a > 0.01:
			var band_cy: float = h * 0.205
			var band_h: float = (74.0 if _intro_is_boss else 58.0) * (0.45 + 0.55 * rib_in)
			var skew: float = 28.0
			var x_slide: float = (1.0 - rib_in) * -140.0 + rib_out * 140.0
			var band: PackedVector2Array = PackedVector2Array([
				Vector2(x_slide - skew, band_cy - band_h * 0.5),
				Vector2(w + x_slide + skew, band_cy - band_h * 0.5 - 6.0),
				Vector2(w + x_slide - skew, band_cy + band_h * 0.5 - 6.0),
				Vector2(x_slide + skew, band_cy + band_h * 0.5),
			])
			draw_colored_polygon(band, Color(0.05, 0.04, 0.07, 0.88 * rib_a))
			draw_line(band[0], band[1], Color(_intro_accent.r * 1.4, _intro_accent.g * 1.4, _intro_accent.b * 1.4, rib_a), 3.0, true)
			draw_line(band[3], band[2], Color(_intro_accent.r * 1.4, _intro_accent.g * 1.4, _intro_accent.b * 1.4, rib_a), 3.0, true)
			var font_i: Font = theme.default_font if (theme != null and theme.default_font != null) else UiTheme.get_ui_font()
			if font_i != null:
				var fsz_t: int = 30 if _intro_is_boss else 24
				draw_string(font_i, Vector2(x_slide, band_cy + 4.0), _intro_title, HORIZONTAL_ALIGNMENT_CENTER, w, fsz_t, Color(1.0, 0.96, 0.86, rib_a))
				if _intro_sub != "":
					draw_string(font_i, Vector2(x_slide, band_cy + 26.0), _intro_sub, HORIZONTAL_ALIGNMENT_CENTER, w, 13, Color(_intro_accent.r, _intro_accent.g, _intro_accent.b, rib_a))


func _draw_crescent_arc(center: Vector2, rad: float, ang0: float, ang1: float, max_thick: float, col: Color) -> void:
	if ang1 <= ang0 + 0.05:
		return
	var segs: int = 16
	for i: int in range(segs):
		var u0: float = float(i) / float(segs)
		var u1: float = float(i + 1) / float(segs)
		var a0: float = lerpf(ang0, ang1, u0)
		var a1: float = lerpf(ang0, ang1, u1)
		var t0: float = maxf(1.2, max_thick * sin(u0 * PI))
		var t1: float = maxf(1.2, max_thick * sin(u1 * PI))
		var r_out0: float = rad + t0 * 0.35
		var r_in0: float = maxf(2.0, rad - t0 * 0.65)
		var r_out1: float = rad + t1 * 0.35
		var r_in1: float = maxf(2.0, rad - t1 * 0.65)
		var q: PackedVector2Array = PackedVector2Array([
			center + Vector2(cos(a0), sin(a0)) * r_out0,
			center + Vector2(cos(a1), sin(a1)) * r_out1,
			center + Vector2(cos(a1), sin(a1)) * r_in1,
			center + Vector2(cos(a0), sin(a0)) * r_in0,
		])
		draw_colored_polygon(q, col)


func _quad_bezier(p0: Vector2, p1: Vector2, p2: Vector2, t: float) -> Vector2:
	var inv: float = 1.0 - t
	return p0 * (inv * inv) + p1 * (2.0 * inv * t) + p2 * (t * t)
