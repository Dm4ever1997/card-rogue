class_name DeckPileWidget
extends Control

signal pile_clicked

var _title: String = "抽牌"
var _accent: Color = UiTheme.COL_GOLD
var _count: int = 0
var _use_stack_art: bool = true
var _hovered: bool = false
var _pulse: float = 0.0

var _art_rect: TextureRect = null
var _badge_lbl: Label = null
var _name_lbl: Label = null


func _init(title: String = "抽牌", accent: Color = UiTheme.COL_GOLD, use_stack_art: bool = true) -> void:
	_title = title
	_accent = accent
	_use_stack_art = use_stack_art
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	pivot_offset_ratio = Vector2(0.5, 0.5)
	custom_minimum_size = Vector2(68.0, 86.0) if use_stack_art else Vector2(54.0, 52.0)
	_build()
	mouse_entered.connect(func() -> void:
		_hovered = true
		queue_redraw()
	)
	mouse_exited.connect(func() -> void:
		_hovered = false
		queue_redraw()
	)


func _build() -> void:
	if _use_stack_art:
		_art_rect = TextureRect.new()
		_art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_art_rect.anchor_left = 0.04
		_art_rect.anchor_right = 0.96
		_art_rect.anchor_top = 0.02
		_art_rect.anchor_bottom = 0.80
		add_child(_art_rect)

	_name_lbl = Label.new()
	_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_lbl.text = _title
	_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_lbl.add_theme_font_size_override("font_size", 10)
	_name_lbl.add_theme_color_override("font_color", Color("#EFE7D6"))
	_name_lbl.add_theme_color_override("font_outline_color", Color("#05070A"))
	_name_lbl.add_theme_constant_override("outline_size", 3)
	_name_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_name_lbl.offset_top = -17.0
	add_child(_name_lbl)

	_badge_lbl = Label.new()
	_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_lbl.text = "0"
	_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge_lbl.add_theme_font_size_override("font_size", 12 if _use_stack_art else 11)
	_badge_lbl.add_theme_color_override("font_color", Color("#FFF8EB"))
	_badge_lbl.add_theme_color_override("font_outline_color", Color("#05070A"))
	_badge_lbl.add_theme_constant_override("outline_size", 3)
	add_child(_badge_lbl)


func _ready() -> void:
	if _art_rect != null:
		_art_rect.texture = ArtRegistry.get_hud_texture("hud_deck_stack")
	_position_badge()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_position_badge()


func _position_badge() -> void:
	if _badge_lbl == null:
		return
	if _use_stack_art:
		_badge_lbl.position = Vector2(size.x - 28.0, size.y - 42.0)
		_badge_lbl.size = Vector2(26.0, 26.0)
	else:
		_badge_lbl.position = Vector2(size.x * 0.5 - 14.0, 6.0)
		_badge_lbl.size = Vector2(28.0, 24.0)


func set_count(cnt: int) -> void:
	if cnt != _count:
		_pulse = 1.0
	_count = cnt
	if _badge_lbl != null:
		_badge_lbl.text = str(cnt)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			pile_clicked.emit()
			accept_event()
	elif event.is_action_pressed("ui_accept"):
		pile_clicked.emit()
		accept_event()


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var target_s: float = 1.08 if _hovered else 1.0
	target_s += _pulse * 0.14
	scale = Vector2.ONE * lerpf(scale.x, target_s, clampf(delta * 14.0, 0.0, 1.0))
	if _pulse > 0.0:
		_pulse = maxf(0.0, _pulse - delta * 3.8)
		queue_redraw()


func _draw() -> void:
	var c: Vector2 = size * 0.5
	if _use_stack_art:
		# Soft ground shadow under card deck stack
		draw_set_transform(Vector2(c.x, size.y - 20.0), 0.0, Vector2(1.0, 0.30))
		draw_circle(Vector2.ZERO, size.x * 0.44, Color(0.0, 0.0, 0.0, 0.55))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if _hovered:
			draw_circle(Vector2(c.x, size.y * 0.40), size.x * 0.44, Color(_accent.r, _accent.g, _accent.b, 0.22))
		# Procedural fallback stacked cards if texture missing
		if _art_rect == null or _art_rect.texture == null:
			for i: int in range(3):
				var off: float = float(2 - i) * 3.0
				draw_rect(Rect2(12.0 - off * 0.5, 10.0 + off, size.x - 24.0, size.y - 38.0), Color("#1A202C"))
				draw_rect(Rect2(12.0 - off * 0.5, 10.0 + off, size.x - 24.0, size.y - 38.0), _accent, false, 1.5)
		# Brass riveted count seal medallion
		var bc: Vector2 = Vector2(size.x - 15.0, size.y - 29.0)
		draw_circle(bc, 13.0, Color("#0A0D12"))
		draw_circle(bc, 11.5, Color("#2D2114").lerp(_accent, 0.28))
		draw_arc(bc, 11.5, 0.0, TAU, 20, _accent if _count > 0 else Color("#5A564E"), 2.0, true)
	else:
		# Compact forged ash-urn badge for Exhaust Pile
		var uc: Vector2 = Vector2(c.x, 18.0)
		draw_circle(uc, 16.0, Color(0.07, 0.08, 0.11, 0.92))
		draw_arc(uc, 15.5, 0.0, TAU, 20, _accent if _count > 0 else Color("#544A42"), 2.0, true)
		if _hovered:
			draw_circle(uc, 18.0, Color(_accent.r, _accent.g, _accent.b, 0.20))
