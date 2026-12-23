class_name VfxLayer
extends Control

var _rings: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _beams: Array[Dictionary] = []
var _slashes: Array[Dictionary] = []
var _afterimages: Array[Dictionary] = []
var _flashes: Array[Dictionary] = []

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
	z_index = 42
	_rng.seed = 9001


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
	var n: int = mini(46, maxi(6, count))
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


func spawn_number(global_pos: Vector2, text: String, color: Color, scale_mult: float = 1.0) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var fsz: int = int(roundf(25.0 * clampf(scale_mult, 0.78, 1.85)))
	lbl.add_theme_font_size_override("font_size", fsz)
	# Bright warm HDR-kissed foreground + thick dark ink stroke for Balatro punch!
	lbl.add_theme_color_override("font_color", color.lerp(Color.WHITE, 0.18))
	lbl.add_theme_color_override("font_outline_color", Color("#05060A"))
	lbl.add_theme_constant_override("outline_size", 8)
	lbl.size = Vector2(240.0, 44.0)
	var jitter_x: float = _rng.randf_range(-20.0, 20.0)
	var base_p: Vector2 = (global_pos - global_position) + Vector2(-120.0 + jitter_x, -38.0)
	lbl.position = base_p
	lbl.pivot_offset_ratio = Vector2(0.5, 0.5)
	lbl.scale = Vector2(0.35, 0.35)
	lbl.rotation_degrees = _rng.randf_range(-9.0, 9.0)
	add_child(lbl)

	var drift_x: float = _rng.randf_range(-24.0, 24.0)
	var tw: Tween = lbl.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(lbl, "scale", Vector2(1.38, 1.38), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "position", base_p + Vector2(drift_x, -64.0), 0.72).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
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


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	var dt: float = clampf(float(now - _last_usec) / 1000000.0, 0.0, 0.05)
	_last_usec = now
	_anim_t += dt

	var dirty: bool = _aim_active or _overdrive_active
	for arr: Array[Dictionary] in [_rings, _beams, _slashes, _afterimages, _flashes]:
		var idx: int = arr.size() - 1
		while idx >= 0:
			var item: Dictionary = arr[idx]
			var nt: float = float(item["t"]) + dt
			if nt >= float(item["dur"]):
				arr.remove_at(idx)
			else:
				item["t"] = nt
			dirty = true
			idx -= 1

	var j: int = _sparks.size() - 1
	while j >= 0:
		var s: Dictionary = _sparks[j]
		var st: float = float(s["t"]) + dt
		if st >= float(s["dur"]):
			_sparks.remove_at(j)
		else:
			s["t"] = st
			var vel: Vector2 = s["vel"] as Vector2
			var pos: Vector2 = s["pos"] as Vector2
			vel.y += 420.0 * dt
			vel *= 0.94
			pos += vel * dt
			s["vel"] = vel
			s["pos"] = pos
		dirty = true
		j -= 1

	if dirty:
		queue_redraw()


func _draw() -> void:
	# 1. Ghost afterimage silhouettes from dynamic unit lunges
	for ai: Dictionary in _afterimages:
		var frac: float = float(ai["t"]) / float(ai["dur"])
		var alpha: float = (1.0 - frac) * 0.42
		var col: Color = ai["color"] as Color
		var tex: Texture2D = ai["tex"] as Texture2D
		var r: Rect2 = ai["rect"] as Rect2
		draw_texture_rect(tex, r, false, Color(col.r * 1.4, col.g * 1.4, col.b * 1.4, alpha))

	# 2. Overdrive crimson-gold screen edge glow (< 1.5 Hz safe pulse)
	if _overdrive_active:
		var pulse: float = 0.55 if _reduce_flash else (0.50 + 0.35 * sin(_anim_t * 4.8))
		var edge_col: Color = Color(1.35, 0.20, 0.14, 0.26 * pulse)
		var gold_col: Color = Color(1.45, 0.85, 0.20, 0.18 * pulse)
		var w: float = size.x
		var h: float = size.y
		draw_rect(Rect2(0.0, 0.0, w, 10.0), edge_col)
		draw_rect(Rect2(0.0, h - 10.0, w, 10.0), edge_col)
		draw_rect(Rect2(0.0, 0.0, 10.0, h), edge_col)
		draw_rect(Rect2(w - 10.0, 0.0, 10.0, h), edge_col)
		draw_rect(Rect2(2.0, 2.0, w - 4.0, h - 4.0), gold_col, false, 2.5)

	# 3. Impact flashes (HDR starburst core)
	for fl: Dictionary in _flashes:
		var frac: float = float(fl["t"]) / float(fl["dur"])
		var alpha: float = (1.0 - frac)
		var pos: Vector2 = fl["pos"] as Vector2
		var rad: float = float(fl["r"]) * (0.65 + frac * 0.85)
		var col: Color = fl["color"] as Color
		draw_circle(pos, rad, Color(col.r * 1.5, col.g * 1.5, col.b * 1.5, alpha * 0.38))
		draw_circle(pos, rad * 0.45, Color(1.9, 1.75, 1.45, alpha * 0.85))

	# 4. Crackling elemental energy beams / lightning bolts
	for b: Dictionary in _beams:
		var frac: float = float(b["t"]) / float(b["dur"])
		var alpha: float = 1.0 - frac
		var col: Color = b["color"] as Color
		var a: Vector2 = b["a"] as Vector2
		var bpos: Vector2 = b["b"] as Vector2
		draw_line(a, bpos, Color(col.r * 1.4, col.g * 1.4, col.b * 1.4, alpha * 0.48), 18.0 * alpha, true)
		var pts: PackedVector2Array = b["pts"] as PackedVector2Array
		draw_polyline(pts, Color(col.r * 1.6, col.g * 1.6, col.b * 1.6, alpha * 0.90), 6.0 * alpha, true)
		draw_polyline(pts, Color(2.0, 1.95, 1.85, alpha), 2.5 * alpha, true)

	# 5. Hades-style tapered crescent slash arcs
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

	# 6. Expanding shockwave rings
	for r: Dictionary in _rings:
		var frac: float = float(r["t"]) / float(r["dur"])
		var eased: float = 1.0 - (1.0 - frac) * (1.0 - frac)
		var rad: float = float(r["max_r"]) * eased
		var alpha: float = 1.0 - frac
		var col: Color = r["color"] as Color
		draw_arc(r["pos"] as Vector2, rad, 0.0, TAU, 40, Color(col.r * 1.45, col.g * 1.45, col.b * 1.45, alpha * 0.82), maxf(1.5, 6.5 * alpha), true)
		draw_arc(r["pos"] as Vector2, maxf(1.0, rad * 0.84), 0.0, TAU, 32, Color(1.9, 1.8, 1.6, alpha * 0.42), maxf(1.0, 2.2 * alpha), true)

	# 7. Directional velocity-streaked HDR sparks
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

	# 8. Luminous Bezier aiming ribbon + forged damage preview crest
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

		# Pulsing target lock reticle ring at endpoint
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


func _draw_crescent_arc(center: Vector2, rad: float, ang0: float, ang1: float, max_thick: float, col: Color) -> void:
	if ang1 <= ang0 + 0.05:
		return
	# Draw as a clean strip of non-degenerate convex quads to prevent triangulation failure at crescent tips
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
