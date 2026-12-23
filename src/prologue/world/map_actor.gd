class_name PrologueMapActor
extends Node2D

# Visual actor for NPCs, optional visible enemies, props, and POI ground markers.
# Marker kinds: "none" | "main" (gold) | "clue" (cyan) | "event" (amber) | "enemy" (red) | "exit" (green) | "npc" (soft gold)

var actor_id: String = ""
var marker_kind: String = "none"
var marker_active: bool = true
var highlighted: bool = false
var alert_radius: float = 0.0
var steam_active: bool = false
var sprite_tex: Texture2D = null

var _anim_sprite: AnimatedSprite2D = null
var _static_sprite: Sprite2D = null
var _shadow_rx: float = 20.0
var _shadow_ry: float = 8.5
var _marker_y: float = -108.0
var _t: float = 0.0
var _steam_puffs: Array[Dictionary] = []
var _label_tag: String = ""


func setup_npc_sheet(
	id: String,
	sprite_file: String,
	cols: int = 2,
	rows: int = 1,
	frame_w: int = 96,
	frame_h: int = 128,
	anchor_y: int = 118,
	mkind: String = "npc",
	tag: String = ""
) -> void:
	actor_id = id
	marker_kind = mkind
	_label_tag = tag
	_clear_visuals()
	sprite_tex = PrologueTheme.load_sprite(sprite_file)
	var sf: SpriteFrames = SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	sf.add_animation("idle")
	sf.set_animation_loop("idle", true)
	sf.set_animation_speed("idle", 2.2)
	if sprite_tex != null:
		var use_cols: int = maxi(1, cols)
		var use_row: int = 0
		if rows >= 4:
			# 4x4 sheet (e.g. npc_418_sheet.png): row 0 = facing down; use frames 0 & 2 for gentle idle
			for fi: int in [0, 2]:
				var at: AtlasTexture = AtlasTexture.new()
				at.atlas = sprite_tex
				at.region = Rect2(float(fi * frame_w), float(use_row * frame_h), float(frame_w), float(frame_h))
				sf.add_frame("idle", at)
		else:
			for c: int in range(use_cols):
				var at2: AtlasTexture = AtlasTexture.new()
				at2.atlas = sprite_tex
				at2.region = Rect2(float(c * frame_w), 0.0, float(frame_w), float(frame_h))
				sf.add_frame("idle", at2)
	_anim_sprite = AnimatedSprite2D.new()
	_anim_sprite.centered = true
	_anim_sprite.offset = Vector2(0.0, float(frame_h) * 0.5 - float(anchor_y))
	_anim_sprite.sprite_frames = sf
	add_child(_anim_sprite)
	_anim_sprite.play("idle")
	_shadow_rx = float(frame_w) * 0.24
	_shadow_ry = float(frame_w) * 0.10
	_marker_y = -float(anchor_y) - 6.0
	queue_redraw()


func setup_enemy_sprite(id: String, sprite_file: String, radius: float = 95.0, tag: String = "") -> void:
	setup_npc_sheet(id, sprite_file, 2, 1, 128, 128, 120, "enemy", tag)
	alert_radius = radius
	_shadow_rx = 34.0
	_shadow_ry = 13.0
	_marker_y = -126.0
	queue_redraw()


func setup_prop(
	id: String,
	prop_file: String,
	mkind: String = "clue",
	prop_scale: float = 0.72,
	foot_y_ratio: float = 0.88,
	tag: String = ""
) -> void:
	actor_id = id
	marker_kind = mkind
	_label_tag = tag
	_clear_visuals()
	sprite_tex = PrologueTheme.load_prop(prop_file)
	_static_sprite = Sprite2D.new()
	_static_sprite.texture = sprite_tex
	_static_sprite.centered = true
	_static_sprite.scale = Vector2(prop_scale, prop_scale)
	if sprite_tex != null:
		var sz: Vector2 = sprite_tex.get_size()
		_static_sprite.offset = Vector2(0.0, sz.y * (0.5 - foot_y_ratio))
		_shadow_rx = clampf(sz.x * prop_scale * 0.36, 18.0, 140.0)
		_shadow_ry = clampf(_shadow_rx * 0.38, 7.0, 46.0)
		_marker_y = -sz.y * prop_scale * foot_y_ratio - 12.0
	add_child(_static_sprite)
	queue_redraw()


func setup_marker_only(id: String, mkind: String, tag: String = "") -> void:
	actor_id = id
	marker_kind = mkind
	_label_tag = tag
	_clear_visuals()
	_shadow_rx = 0.0
	_shadow_ry = 0.0
	_marker_y = -32.0
	queue_redraw()


func enable_steam(enabled: bool) -> void:
	steam_active = enabled
	if enabled and _steam_puffs.is_empty():
		for i: int in range(8):
			_steam_puffs.append({
				"phase": float(i) / 8.0,
				"x_off": sin(float(i) * 2.1) * 14.0,
				"rad": 6.0 + float(i % 3) * 3.0,
			})
	queue_redraw()


func set_marker_state(active: bool, kind_override: String = "") -> void:
	marker_active = active
	if kind_override != "":
		marker_kind = kind_override
	queue_redraw()


func set_highlighted(is_hi: bool) -> void:
	if highlighted == is_hi:
		return
	highlighted = is_hi
	if _static_sprite != null:
		_static_sprite.modulate = Color(1.18, 1.14, 1.04, 1.0) if highlighted else Color.WHITE
	if _anim_sprite != null:
		_anim_sprite.modulate = Color(1.15, 1.12, 1.04, 1.0) if highlighted else Color.WHITE
	queue_redraw()


func _clear_visuals() -> void:
	if _anim_sprite != null and is_instance_valid(_anim_sprite):
		_anim_sprite.queue_free()
		_anim_sprite = null
	if _static_sprite != null and is_instance_valid(_static_sprite):
		_static_sprite.queue_free()
		_static_sprite = null


func _process(delta: float) -> void:
	_t += delta
	if _anim_sprite != null:
		var breathe: float = 1.0 + sin(_t * 2.6 + float(actor_id.hash() % 17)) * 0.014
		_anim_sprite.scale = Vector2(1.0, breathe)
	if marker_active or alert_radius > 0.0 or steam_active or highlighted:
		queue_redraw()


func _marker_color() -> Color:
	match marker_kind:
		"main":
			return PrologueTheme.COL_GOLD_BRIGHT
		"clue":
			return PrologueTheme.COL_CYAN
		"event":
			return PrologueTheme.COL_AMBER
		"enemy":
			return PrologueTheme.COL_RED
		"exit":
			return PrologueTheme.COL_GREEN
		"npc":
			return Color("#D6C295")
		_:
			return PrologueTheme.COL_GOLD


func _draw() -> void:
	# 1. Soft ground shadow
	if _shadow_rx > 1.0:
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(20):
			var a: float = float(i) * TAU / 20.0
			pts.append(Vector2(cos(a) * _shadow_rx, sin(a) * _shadow_ry + 2.0))
		draw_colored_polygon(pts, Color(0.02, 0.04, 0.08, 0.50))

	# 2. Optional enemy dynamic red alert circle
	if alert_radius > 0.0 and marker_active:
		var pulse: float = 0.65 + 0.35 * sin(_t * 4.2)
		var ring_pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(33):
			var a: float = float(i) * TAU / 32.0
			ring_pts.append(Vector2(cos(a) * alert_radius, sin(a) * alert_radius * 0.56))
		draw_colored_polygon(ring_pts, Color(0.88, 0.22, 0.24, 0.12 * pulse))
		draw_polyline(ring_pts, Color(0.95, 0.36, 0.36, 0.72 * pulse), 2.0, true)

	# 3. Ground POI halo + floating beacon
	if marker_active and marker_kind != "none":
		var col: Color = _marker_color()
		var p: float = 0.70 + 0.30 * sin(_t * 3.4)
		var hr: float = (28.0 if highlighted else 22.0) * (0.94 + 0.08 * p)
		var halo: PackedVector2Array = PackedVector2Array()
		for i: int in range(25):
			var a: float = float(i) * TAU / 24.0
			halo.append(Vector2(cos(a) * hr, sin(a) * hr * 0.48))
		draw_colored_polygon(halo, Color(col.r, col.g, col.b, (0.24 if highlighted else 0.14) * p))
		draw_polyline(halo, Color(col.r, col.g, col.b, (0.92 if highlighted else 0.65) * p), 2.0 if highlighted else 1.4, true)

		# For marker-only event anchors (e.g. P4 D1), render a tasteful pulsing diamond core inside the ring
		if _anim_sprite == null and _static_sprite == null and marker_kind == "event":
			var core_r: float = (9.5 if highlighted else 7.5) * (0.92 + 0.14 * p)
			var core_pts: PackedVector2Array = PackedVector2Array([
				Vector2(0.0, -core_r * 0.52),
				Vector2(core_r, 0.0),
				Vector2(0.0, core_r * 0.52),
				Vector2(-core_r, 0.0),
			])
			draw_colored_polygon(core_pts, Color(col.r, col.g, col.b, 0.78 * p))
			draw_polyline(PackedVector2Array([core_pts[0], core_pts[1], core_pts[2], core_pts[3], core_pts[0]]), Color("#FFFDF5", 0.85 * p), 1.3, true)

		# Floating diamond beacon above actor
		var bob: float = sin(_t * 3.0) * 4.0
		var bc: Vector2 = Vector2(0.0, _marker_y + bob)
		var dr: float = 8.5 if highlighted else 6.8
		var dia: PackedVector2Array = PackedVector2Array([
			bc + Vector2(0.0, -dr),
			bc + Vector2(dr * 0.78, 0.0),
			bc + Vector2(0.0, dr),
			bc + Vector2(-dr * 0.78, 0.0),
		])
		draw_colored_polygon(dia, Color(col.r, col.g, col.b, 0.94))
		draw_polyline(PackedVector2Array([dia[0], dia[1], dia[2], dia[3], dia[0]]), Color("#FFFDF5"), 1.3, true)
		if _anim_sprite == null and _static_sprite == null and marker_kind == "event":
			var outer_dr: float = dr + 4.5 + 1.8 * p
			var odia: PackedVector2Array = PackedVector2Array([
				bc + Vector2(0.0, -outer_dr),
				bc + Vector2(outer_dr * 0.78, 0.0),
				bc + Vector2(0.0, outer_dr),
				bc + Vector2(-outer_dr * 0.78, 0.0),
				bc + Vector2(0.0, -outer_dr),
			])
			draw_polyline(odia, Color(col.r, col.g, col.b, 0.55 * p), 1.2, true)

		if highlighted and _label_tag != "":
			var font: Font = UiTheme.get_ui_font()
			if font != null:
				var fsz: int = 13
				var tsz: Vector2 = font.get_string_size(_label_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
				var pill: Rect2 = Rect2(-tsz.x * 0.5 - 10.0, bc.y - 30.0, tsz.x + 20.0, 22.0)
				draw_rect(pill, Color(0.05, 0.08, 0.14, 0.92))
				draw_rect(pill, col, false, 1.4)
				draw_string(font, Vector2(pill.position.x + 10.0, pill.position.y + 15.5), _label_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, PrologueTheme.COL_TEXT_WARM)

	# 4. Steam particle puffs for unfixed pipe leaks
	if steam_active:
		for pf: Dictionary in _steam_puffs:
			var u: float = fposmod(_t * 0.55 + float(pf["phase"]), 1.0)
			var px: float = float(pf["x_off"]) + sin(u * 5.0) * 6.0
			var py: float = -34.0 - u * 54.0
			var rr: float = float(pf["rad"]) * (0.7 + u * 1.4)
			var a: float = sin(u * PI) * 0.42
			draw_circle(Vector2(px, py), rr, Color(0.78, 0.90, 0.96, a))
