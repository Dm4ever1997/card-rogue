class_name WeatherAstrolabeSlot
extends Control

signal slot_hovered(entering: bool)

var _weather_id: String = "calm"
var _is_current: bool = false
var _is_overclock: bool = false
var _badge_tag: String = ""
var _name_short: String = ""
var _mult_tag: String = ""
var _hovered: bool = false
var _anim_t: float = 0.0


func _init(is_current: bool = false, badge_tag: String = "") -> void:
	_is_current = is_current
	_badge_tag = badge_tag
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(132.0 if is_current else 42.0, 42.0 if is_current else 36.0)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_entered.connect(func() -> void:
		_hovered = true
		slot_hovered.emit(true)
		queue_redraw()
	)
	mouse_exited.connect(func() -> void:
		_hovered = false
		slot_hovered.emit(false)
		queue_redraw()
	)


func set_weather(weather_id: String, name_str: String, mult_str: String, overclock_active: bool) -> void:
	_weather_id = weather_id
	_name_short = name_str
	_mult_tag = mult_str
	_is_overclock = overclock_active
	queue_redraw()


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_anim_t += delta
	if _is_current or _hovered:
		queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	var col: Color = UiTheme.weather_badge_color(_weather_id)
	var medal_r: float = 17.0 if _is_current else 13.5
	var mc: Vector2 = Vector2(medal_r + 4.0, h * 0.5) if _is_current else Vector2(w * 0.5, h * 0.5 - 2.0)

	if _is_current:
		# Sleek dark brass-trimmed backing capsule behind active astrolabe dial + tiny name/mult
		var cap: Rect2 = Rect2(medal_r + 2.0, h * 0.5 - 15.0, maxf(60.0, w - medal_r - 6.0), 30.0)
		draw_rect(cap, Color(0.06, 0.08, 0.11, 0.88))
		draw_rect(cap, col if _is_overclock else Color(0.58, 0.44, 0.28, 0.72), false, 1.5 if _is_overclock else 1.1)
		if _is_overclock:
			var p: float = 0.65 + 0.35 * sin(_anim_t * 5.2)
			draw_circle(mc, medal_r + 6.0, Color(col.r * 1.4, col.g * 1.4, col.b * 1.4, 0.22 * p))
		var font: Font = UiTheme.get_ui_font()
		if font != null:
			draw_string(font, Vector2(mc.x + medal_r + 7.0, h * 0.5 - 1.0), _name_short, HORIZONTAL_ALIGNMENT_LEFT, w - mc.x - medal_r - 12.0, 11, col.lerp(Color.WHITE, 0.22))
			if _mult_tag != "":
				draw_string(font, Vector2(mc.x + medal_r + 7.0, h * 0.5 + 11.0), _mult_tag, HORIZONTAL_ALIGNMENT_LEFT, w - mc.x - medal_r - 12.0, 9, Color("#D8C7A6"))

	# Sculpted brass astrolabe medallion bezel
	draw_circle(mc, medal_r + 2.0, Color(0.04, 0.05, 0.08, 0.96))
	draw_circle(mc, medal_r, Color(col.r * 0.18, col.g * 0.18, col.b * 0.20, 0.98))
	draw_arc(mc, medal_r, 0.0, TAU, 24, col if (_is_current or _hovered) else Color(0.55, 0.44, 0.28, 0.82), 2.2 if _is_current else 1.6, true)
	# Rotating delicate brass orbital tick marks on active dial
	if _is_current:
		var ang_base: float = _anim_t * 0.42
		for ti: int in range(4):
			var a: float = ang_base + float(ti) * PI * 0.5
			draw_line(mc + Vector2(cos(a) * (medal_r - 2.0), sin(a) * (medal_r - 2.0)), mc + Vector2(cos(a) * (medal_r + 2.5), sin(a) * (medal_r + 2.5)), UiTheme.COL_GOLD, 1.5)

	_draw_weather_glyph(mc, medal_r * 0.56, _weather_id, col.lerp(Color.WHITE, 0.20))

	if not _is_current and _badge_tag != "":
		var font2: Font = UiTheme.get_ui_font()
		if font2 != null:
			draw_string(font2, Vector2(0.0, h - 1.0), _badge_tag, HORIZONTAL_ALIGNMENT_CENTER, w, 8, Color(0.84, 0.78, 0.66, 0.82))


func _draw_weather_glyph(c: Vector2, r: float, wid: String, col: Color) -> void:
	match wid:
		"heatwave", "solar_storm":
			draw_circle(c, r * 0.52, col)
			for i: int in range(8):
				var a: float = float(i) * TAU / 8.0 + (_anim_t * 0.8 if _is_current else 0.0)
				draw_line(c + Vector2(cos(a) * r * 0.70, sin(a) * r * 0.70), c + Vector2(cos(a) * r * 1.10, sin(a) * r * 1.10), col, 1.8)
		"rich_oxygen":
			draw_circle(c + Vector2(-r * 0.28, r * 0.22), r * 0.40, Color(col.r, col.g, col.b, 0.35))
			draw_arc(c + Vector2(-r * 0.28, r * 0.22), r * 0.40, 0.0, TAU, 12, col, 1.6, true)
			draw_arc(c + Vector2(r * 0.32, -r * 0.28), r * 0.28, 0.0, TAU, 12, col, 1.5, true)
			draw_circle(c + Vector2(r * 0.16, r * 0.40), r * 0.14, col)
		"gale", "tempest":
			for li: int in range(3):
				var ly: float = -r * 0.45 + float(li) * r * 0.45
				var lx0: float = -r * 0.85
				var lx1: float = r * (0.72 if li != 1 else 0.92)
				draw_line(c + Vector2(lx0, ly), c + Vector2(lx1, ly), col, 1.8, true)
				draw_arc(c + Vector2(lx1, ly - 2.4), 2.4, 0.0, PI * 1.2, 8, col, 1.4, true)
		"heavy_gravity", "event_horizon":
			draw_circle(c, r * 0.32, Color("#05040A"))
			draw_arc(c, r * 0.36, 0.0, TAU, 12, col, 1.6, true)
			draw_set_transform(c, -0.35, Vector2(1.0, 0.42))
			draw_arc(Vector2.ZERO, r * 0.98, 0.0, TAU, 18, col, 1.7, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"cold_snap", "absolute_zero":
			for si: int in range(3):
				var a: float = float(si) * PI / 3.0
				var dv: Vector2 = Vector2(cos(a) * r * 0.95, sin(a) * r * 0.95)
				draw_line(c - dv, c + dv, col, 1.6, true)
			draw_circle(c, r * 0.20, Color.WHITE)
		"aurora", "prism_aurora":
			var pts1: PackedVector2Array = PackedVector2Array()
			var pts2: PackedVector2Array = PackedVector2Array()
			for xi: int in range(9):
				var u: float = float(xi) / 8.0
				var px: float = c.x + (u - 0.5) * r * 1.9
				pts1.append(Vector2(px, c.y - r * 0.22 + sin(u * PI * 2.0 + _anim_t * 2.0) * r * 0.28))
				pts2.append(Vector2(px, c.y + r * 0.28 + sin(u * PI * 2.0 + 1.2 + _anim_t * 1.6) * r * 0.24))
			draw_polyline(pts1, Color("#34D399"), 1.8, true)
			draw_polyline(pts2, Color("#F472B6"), 1.8, true)
		_:
			# Calm 4-point celestial star
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(0.0, -r * 0.95), c + Vector2(r * 0.26, -r * 0.26),
				c + Vector2(r * 0.95, 0.0), c + Vector2(r * 0.26, r * 0.26),
				c + Vector2(0.0, r * 0.95), c + Vector2(-r * 0.26, r * 0.26),
				c + Vector2(-r * 0.95, 0.0), c + Vector2(-r * 0.26, -r * 0.26),
			]), col)
