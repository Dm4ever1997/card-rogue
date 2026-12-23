class_name PrologueMinimapWidget
extends PanelContainer

signal world_map_requested

const EXPANDED_W: float = 212.0
const EXPANDED_H: float = 152.0
const COLLAPSED_H: float = 32.0
const CANVAS_W: float = 196.0
const CANVAS_H: float = 110.0

var _title_lbl: Label = null
var _toggle_btn: Button = null
var _canvas: Control = null
var _collapsed: bool = false

var _area_id: String = "p1_pipe"
var _area_size: Vector2 = Vector2(1920.0, 1080.0)
var _walls: Array[PackedVector2Array] = []
var _portals: Array[Dictionary] = []
var _pois: Array[Dictionary] = []
var _objective_pos: Vector2 = Vector2(-1.0, -1.0)
var _player_pos: Vector2 = Vector2(180.0, 855.0)
var _player_facing: String = "right"
var _t: float = 0.0


func _ready() -> void:
	theme = PrologueTheme.build_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.043, 0.070, 0.120, 0.92), PrologueTheme.COL_GOLD, 1, 8, 8, 6))
	_build_ui()
	_apply_size()


func _build_ui() -> void:
	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	add_child(vb)

	var hdr: HBoxContainer = HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	vb.add_child(hdr)

	_title_lbl = Label.new()
	_title_lbl.text = "9F · 管廊"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.clip_text = true
	_title_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_title_lbl.add_theme_font_size_override("font_size", 12)
	_title_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	hdr.add_child(_title_lbl)

	var m_hint: Label = Label.new()
	m_hint.text = "[M]"
	m_hint.add_theme_font_size_override("font_size", 11)
	m_hint.add_theme_color_override("font_color", PrologueTheme.COL_MUTED)
	hdr.add_child(m_hint)

	_toggle_btn = Button.new()
	_toggle_btn.text = "−"
	_toggle_btn.focus_mode = Control.FOCUS_NONE
	_toggle_btn.custom_minimum_size = Vector2(22.0, 20.0)
	_toggle_btn.add_theme_font_size_override("font_size", 12)
	_toggle_btn.add_theme_stylebox_override("normal", PrologueTheme.make_button(Color(0.08, 0.13, 0.22, 0.90), PrologueTheme.COL_GOLD_DIM, 4, 4, 0))
	_toggle_btn.add_theme_stylebox_override("hover", PrologueTheme.make_button(Color(0.14, 0.22, 0.36, 0.95), PrologueTheme.COL_GOLD_BRIGHT, 4, 4, 0))
	_toggle_btn.pressed.connect(toggle_collapsed)
	hdr.add_child(_toggle_btn)

	_canvas = Control.new()
	_canvas.custom_minimum_size = Vector2(CANVAS_W, CANVAS_H)
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.tooltip_text = "点击或按 M 打开夜城全地图总览"
	_canvas.draw.connect(_draw_minimap)
	_canvas.gui_input.connect(_on_canvas_gui_input)
	vb.add_child(_canvas)


func toggle_collapsed() -> void:
	set_collapsed(not _collapsed)


func set_collapsed(collapsed: bool) -> void:
	_collapsed = collapsed
	if _canvas != null:
		_canvas.visible = not _collapsed
	if _toggle_btn != null:
		_toggle_btn.text = "+" if _collapsed else "−"
	_apply_size()


func is_collapsed() -> bool:
	return _collapsed


func _apply_size() -> void:
	var h: float = COLLAPSED_H if _collapsed else EXPANDED_H
	custom_minimum_size = Vector2(EXPANDED_W, h)
	offset_left = -18.0 - EXPANDED_W
	offset_right = -18.0
	offset_top = 74.0
	offset_bottom = 74.0 + h


func set_area_snapshot(snapshot: Dictionary, short_title: String) -> void:
	_area_id = str(snapshot.get("area_id", _area_id))
	var sz_var: Variant = snapshot.get("size", Vector2(1920.0, 1080.0))
	if sz_var is Vector2:
		_area_size = sz_var as Vector2
	_walls = []
	for w_var: Variant in (snapshot.get("walls", []) as Array):
		if w_var is PackedVector2Array:
			_walls.append(w_var as PackedVector2Array)
	_portals = []
	for p_var: Variant in (snapshot.get("portals", []) as Array):
		if typeof(p_var) == TYPE_DICTIONARY:
			_portals.append(p_var as Dictionary)
	_pois = []
	for poi_var: Variant in (snapshot.get("pois", []) as Array):
		if typeof(poi_var) == TYPE_DICTIONARY:
			_pois.append(poi_var as Dictionary)
	var obj_var: Variant = snapshot.get("objective", Vector2(-1.0, -1.0))
	_objective_pos = obj_var as Vector2 if (obj_var is Vector2) else Vector2(-1.0, -1.0)
	if _title_lbl != null and short_title != "":
		_title_lbl.text = short_title
	if _canvas != null:
		_canvas.queue_redraw()


func update_player(world_pos: Vector2, facing: String = "right") -> void:
	_player_pos = world_pos
	_player_facing = facing
	if _canvas != null and visible and not _collapsed:
		_canvas.queue_redraw()


func get_player_normalized_pos() -> Vector2:
	var w: float = maxf(1.0, _area_size.x)
	var h: float = maxf(1.0, _area_size.y)
	return Vector2(clampf(_player_pos.x / w, 0.0, 1.0), clampf(_player_pos.y / h, 0.0, 1.0))


func get_portal_count() -> int:
	return _portals.size()


func _process(delta: float) -> void:
	if not visible or _collapsed:
		return
	_t += delta
	if _canvas != null:
		_canvas.queue_redraw()


func _on_canvas_gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb: InputEventMouseButton = ev as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			world_map_requested.emit()


func _map_pt(world_pt: Vector2, rect: Rect2) -> Vector2:
	var nx: float = clampf(world_pt.x / maxf(1.0, _area_size.x), 0.0, 1.0)
	var ny: float = clampf(world_pt.y / maxf(1.0, _area_size.y), 0.0, 1.0)
	return Vector2(rect.position.x + nx * rect.size.x, rect.position.y + ny * rect.size.y)


func _draw_icon_or_fallback(slot_key: String, pos: Vector2, sz: float) -> bool:
	var tex: Texture2D = PrologueTheme.load_map_icon(slot_key)
	if tex == null:
		return false
	_canvas.draw_texture_rect(tex, Rect2(pos - Vector2(sz * 0.5, sz * 0.5), Vector2(sz, sz)), false)
	return true


func _draw_minimap() -> void:
	if _canvas == null:
		return
	var r: Rect2 = Rect2(Vector2.ZERO, _canvas.size)
	if r.size.x < 10.0 or r.size.y < 10.0:
		return

	# 1. Walkable steel-blue floor base
	_canvas.draw_rect(r, Color("#1D3354"))

	# 2. Subtract collision wall polygons in deep-navy shadow (true walkable silhouette!)
	for poly: PackedVector2Array in _walls:
		var scaled: PackedVector2Array = PackedVector2Array()
		for pt: Vector2 in poly:
			scaled.append(_map_pt(pt, r))
		if scaled.size() >= 3:
			_canvas.draw_colored_polygon(scaled, Color("#08101C"))

	# 3. Subtle tactical grid overlay
	var grid_col: Color = Color(0.55, 0.72, 0.92, 0.08)
	for gx: int in range(1, 6):
		var x: float = r.position.x + r.size.x * float(gx) / 6.0
		_canvas.draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), grid_col, 1.0)
	for gy: int in range(1, 4):
		var y: float = r.position.y + r.size.y * float(gy) / 4.0
		_canvas.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), grid_col, 1.0)

	# 4. POIs (clues, puzzles, shop, optional battles, events)
	for poi: Dictionary in _pois:
		var kind: String = str(poi.get("kind", "npc"))
		if kind == "npc" or kind == "main":
			continue
		var p: Vector2 = _map_pt(poi["pos"] as Vector2, r)
		if kind == "battle_optional":
			if not _draw_icon_or_fallback("battle_optional", p, 11.0):
				var tri: PackedVector2Array = PackedVector2Array([
					p + Vector2(0.0, -4.5),
					p + Vector2(4.2, 3.5),
					p + Vector2(-4.2, 3.5),
				])
				_canvas.draw_colored_polygon(tri, PrologueTheme.COL_RED)
		elif kind == "shop":
			if not _draw_icon_or_fallback("shop", p, 10.0):
				_canvas.draw_rect(Rect2(p - Vector2(3.5, 3.5), Vector2(7.0, 7.0)), PrologueTheme.COL_GOLD_BRIGHT)
		elif kind == "puzzle":
			if not _draw_icon_or_fallback("puzzle", p, 10.0):
				_canvas.draw_circle(p, 3.6, PrologueTheme.COL_CYAN)
				_canvas.draw_arc(p, 5.2, 0.0, TAU, 14, Color(0.22, 0.74, 0.97, 0.55), 1.0)
		elif kind == "clue":
			if not _draw_icon_or_fallback("clue", p, 9.0):
				_canvas.draw_circle(p, 3.0, PrologueTheme.COL_CYAN)
		elif kind == "event":
			_canvas.draw_circle(p, 3.0, PrologueTheme.COL_AMBER)

	# 5. Physical Portals (green = open, slate gray = locked) + direction ticks
	for pt_d: Dictionary in _portals:
		var pp: Vector2 = _map_pt(pt_d["pos"] as Vector2, r)
		var unlocked: bool = bool(pt_d.get("unlocked", false))
		var pcol: Color = PrologueTheme.COL_GREEN if unlocked else Color("#64748B")
		var slot: String = "portal_open" if unlocked else "portal_locked"
		if not _draw_icon_or_fallback(slot, pp, 12.0):
			var dstr: String = str(pt_d.get("direction", "right"))
			var dv: Vector2 = Vector2.RIGHT
			if dstr == "left":
				dv = Vector2.LEFT
			elif dstr == "up":
				dv = Vector2.UP
			elif dstr == "down":
				dv = Vector2.DOWN
			var perp: Vector2 = Vector2(-dv.y, dv.x)
			var arrow: PackedVector2Array = PackedVector2Array([
				pp + dv * 5.2,
				pp - dv * 3.8 + perp * 4.4,
				pp - dv * 3.8 - perp * 4.4,
			])
			_canvas.draw_colored_polygon(arrow, pcol)
			_canvas.draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[0]]), Color("#FFFDF5", 0.85 if unlocked else 0.45), 1.0, true)

	# 6. Active Main Objective (pulsing golden diamond)
	if _objective_pos.x >= 0.0 and _objective_pos.y >= 0.0:
		var op: Vector2 = _map_pt(_objective_pos, r)
		var pulse: float = 0.65 + 0.35 * sin(_t * 4.5)
		_canvas.draw_arc(op, 6.5 + 3.0 * pulse, 0.0, TAU, 18, Color(0.94, 0.79, 0.46, 0.72 * pulse), 1.3)
		if not _draw_icon_or_fallback("objective", op, 12.0):
			var dia: PackedVector2Array = PackedVector2Array([
				op + Vector2(0.0, -5.0),
				op + Vector2(4.2, 0.0),
				op + Vector2(0.0, 5.0),
				op + Vector2(-4.2, 0.0),
			])
			_canvas.draw_colored_polygon(dia, PrologueTheme.COL_GOLD_BRIGHT)
			_canvas.draw_polyline(PackedVector2Array([dia[0], dia[1], dia[2], dia[3], dia[0]]), Color("#FFFFFF"), 1.0, true)

	# 7. Player Live Marker (pulsing red-gold chevron/beacon)
	var plp: Vector2 = _map_pt(_player_pos, r)
	var p_pulse: float = 0.72 + 0.28 * sin(_t * 5.2)
	_canvas.draw_circle(plp, 7.2 * p_pulse, Color(0.96, 0.36, 0.32, 0.28))
	if not _draw_icon_or_fallback("player", plp, 12.0):
		var fv: Vector2 = Vector2.RIGHT
		if _player_facing == "left":
			fv = Vector2.LEFT
		elif _player_facing == "up":
			fv = Vector2.UP
		elif _player_facing == "down":
			fv = Vector2.DOWN
		var fperp: Vector2 = Vector2(-fv.y, fv.x)
		var tri_p: PackedVector2Array = PackedVector2Array([
			plp + fv * 6.0,
			plp - fv * 4.2 + fperp * 4.6,
			plp - fv * 2.0,
			plp - fv * 4.2 - fperp * 4.6,
		])
		_canvas.draw_colored_polygon(tri_p, Color("#FF6B5B"))
		_canvas.draw_polyline(PackedVector2Array([tri_p[0], tri_p[1], tri_p[2], tri_p[3], tri_p[0]]), Color("#FFF7D6"), 1.3, true)

	# 8. Crisp frame border
	_canvas.draw_rect(r, PrologueTheme.COL_GOLD_DIM, false, 1.2)
