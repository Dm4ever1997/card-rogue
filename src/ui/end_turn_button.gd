class_name EndTurnButton
extends Control

signal pressed

var _title: String = "结束回合"
var _keycap: String = "E"
var _glow_mode: String = "idle" # idle | ready | discard
var _hovered: bool = false
var _held: bool = false
var _anim_t: float = 0.0

var _plate_rect: TextureRect = null
var _title_lbl: Label = null
var _key_lbl: Label = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(158.0, 68.0)
	size = Vector2(158.0, 68.0)
	pivot_offset_ratio = Vector2(0.5, 0.5)
	_build()
	mouse_entered.connect(func() -> void:
		_hovered = true
		queue_redraw()
	)
	mouse_exited.connect(func() -> void:
		_hovered = false
		_held = false
		queue_redraw()
	)


func _build() -> void:
	_plate_rect = TextureRect.new()
	_plate_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_plate_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_plate_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_plate_rect)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 0)
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(vb)

	_title_lbl = Label.new()
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_lbl.text = _title
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 15)
	_title_lbl.add_theme_color_override("font_color", Color("#FFF8EB"))
	_title_lbl.add_theme_color_override("font_outline_color", Color("#05070A"))
	_title_lbl.add_theme_constant_override("outline_size", 4)
	vb.add_child(_title_lbl)

	_key_lbl = Label.new()
	_key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_key_lbl.text = "[ E ]"
	_key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_key_lbl.add_theme_font_size_override("font_size", 9)
	_key_lbl.add_theme_color_override("font_color", UiTheme.COL_GOLD)
	_key_lbl.add_theme_color_override("font_outline_color", Color("#05070A"))
	_key_lbl.add_theme_constant_override("outline_size", 2)
	vb.add_child(_key_lbl)


func _ready() -> void:
	_plate_rect.texture = ArtRegistry.get_hud_texture("hud_end_turn_plate")


func set_mode(title: String, sub: String, glow_mode: String) -> void:
	_title = title
	_keycap = sub
	_glow_mode = glow_mode
	if _title_lbl != null:
		_title_lbl.text = _title
	if _key_lbl != null:
		_key_lbl.text = _keycap
		_key_lbl.add_theme_color_override("font_color", Color("#FCA5A5") if glow_mode == "discard" else (Color("#FEF08A") if glow_mode == "ready" else UiTheme.COL_GOLD))
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_held = true
				position.y += 2.0
				queue_redraw()
			else:
				var fire: bool = _held
				if _held:
					position.y -= 2.0
				_held = false
				queue_redraw()
				if fire:
					pressed.emit()
			accept_event()
	elif event.is_action_pressed("ui_accept"):
		pressed.emit()
		accept_event()


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_anim_t += delta
	var target_s: float = 1.04 if _hovered else 1.0
	if _glow_mode == "ready":
		target_s += 0.015 * sin(_anim_t * 4.5)
	scale = Vector2.ONE * lerpf(scale.x, target_s, clampf(delta * 12.0, 0.0, 1.0))
	if _glow_mode != "idle" or _hovered:
		queue_redraw()


func _draw() -> void:
	var c: Vector2 = size * 0.5
	# Ambient pulsing aura behind plaque (HDR warm amber when EP exhausted, crimson in discard confirm)
	if _glow_mode == "ready":
		var p: float = 0.55 + 0.45 * sin(_anim_t * 4.8)
		draw_set_transform(c, 0.0, Vector2(1.0, 0.48))
		draw_circle(Vector2.ZERO, size.x * 0.48, Color(1.45, 0.85, 0.22, 0.24 * p))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif _glow_mode == "discard":
		var p2: float = 0.55 + 0.45 * sin(_anim_t * 6.0)
		draw_set_transform(c, 0.0, Vector2(1.0, 0.48))
		draw_circle(Vector2.ZERO, size.x * 0.48, Color(1.55, 0.28, 0.16, 0.28 * p2))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif _hovered:
		draw_set_transform(c, 0.0, Vector2(1.0, 0.48))
		draw_circle(Vector2.ZERO, size.x * 0.46, Color(0.96, 0.72, 0.30, 0.18))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Crisp procedural forged plaque fallback if texture hasn't finished generating yet
	if _plate_rect == null or _plate_rect.texture == null:
		var pts: PackedVector2Array = PackedVector2Array([
			Vector2(14.0, 6.0), Vector2(size.x - 14.0, 6.0),
			Vector2(size.x - 3.0, size.y * 0.5),
			Vector2(size.x - 14.0, size.y - 6.0), Vector2(14.0, size.y - 6.0),
			Vector2(3.0, size.y * 0.5),
		])
		var bg: Color = Color("#4A2116") if _glow_mode == "discard" else (Color("#3F2E14") if _glow_mode == "ready" else Color("#181D26"))
		var bd: Color = UiTheme.COL_DANGER if _glow_mode == "discard" else (UiTheme.COL_GOLD if _glow_mode == "ready" else UiTheme.COL_BORDER)
		draw_colored_polygon(pts, bg)
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[4], pts[5], pts[0]]), bd, 2.5, true)
