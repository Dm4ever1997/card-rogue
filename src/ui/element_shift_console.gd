class_name ElementShiftConsole
extends VBoxContainer

signal shift_requested(elem: String)
signal shift_hovered(elem: String, global_rect: Rect2, entering: bool)

var _switches: Dictionary[String, _ElementSwitch] = {}
var _order: Array[String] = ["kinetic", "thermal", "gravity"]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	_build(["kinetic", "thermal", "gravity"])


func setup_order(order: Array[String]) -> void:
	if order.size() < 3:
		return
	for ch: Node in get_children():
		ch.queue_free()
	_switches.clear()
	_order = [order[0], order[1], order[2]]
	_build(_order)


func _build(order: Array[String]) -> void:
	var keys: Array[String] = ["1", "2", "3"]
	for i: int in range(3):
		var el: String = order[i]
		var sw: _ElementSwitch = _ElementSwitch.new(el, keys[i])
		sw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var el_copy: String = el
		sw.pressed_sw.connect(func() -> void: shift_requested.emit(el_copy))
		sw.hovered_sw.connect(func(entering: bool) -> void: shift_hovered.emit(el_copy, sw.get_global_rect(), entering))
		add_child(sw)
		_switches[el] = sw


func update_state(current_elem: String, shift_cost: int, can_shift_map: Dictionary) -> void:
	for el: String in _switches.keys():
		var sw: _ElementSwitch = _switches[el]
		var is_active: bool = (el == current_elem)
		var can_do: bool = bool(can_shift_map.get(el, false))
		sw.set_state(is_active, can_do, shift_cost)


func get_switch_control(elem: String) -> Control:
	return _switches.get(elem, null) as Control


class _ElementSwitch extends Control:
	signal pressed_sw
	signal hovered_sw(entering: bool)

	var _elem: String = "kinetic"
	var _keycap: String = "1"
	var _is_active: bool = false
	var _can_shift: bool = true
	var _cost: int = 1
	var _hovered: bool = false
	var _pressed: bool = false
	var _anim_t: float = 0.0

	func _init(elem: String, keycap: String) -> void:
		_elem = elem
		_keycap = keycap
		custom_minimum_size = Vector2(102.0, 29.0)
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_ALL
		mouse_entered.connect(func() -> void:
			_hovered = true
			hovered_sw.emit(true)
			queue_redraw()
		)
		mouse_exited.connect(func() -> void:
			_hovered = false
			_pressed = false
			hovered_sw.emit(false)
			queue_redraw()
		)

	func set_state(is_active: bool, can_shift: bool, cost: int) -> void:
		_is_active = is_active
		_can_shift = can_shift
		_cost = cost
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					if not _is_active and _can_shift:
						_pressed = true
						queue_redraw()
				else:
					var trigger: bool = (_pressed and not _is_active and _can_shift)
					_pressed = false
					queue_redraw()
					if trigger:
						pressed_sw.emit()
				accept_event()
		elif event.is_action_pressed("ui_accept") and not _is_active and _can_shift:
			pressed_sw.emit()
			accept_event()

	func _process(delta: float) -> void:
		if DisplayServer.get_name() == "headless":
			return
		_anim_t += delta
		if _is_active or _hovered:
			queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var press_y: float = 1.5 if _pressed else 0.0
		var r: Rect2 = Rect2(1.0, 1.0 + press_y, w - 2.0, h - 3.0)
		var col: Color = UiTheme.element_color(_elem)

		# Machined dark-iron bevel plate
		var bg: Color = Color(0.10, 0.12, 0.16, 0.94)
		var bd: Color = Color(0.42, 0.36, 0.28, 0.85)
		if _is_active:
			bg = Color(col.r * 0.24, col.g * 0.24, col.b * 0.24, 0.96)
			bd = col.lerp(Color.WHITE, 0.20)
		elif _hovered and _can_shift:
			bg = Color(0.16, 0.19, 0.25, 0.96)
			bd = col
		elif not _can_shift:
			bg = Color(0.06, 0.07, 0.10, 0.82)
			bd = Color(0.24, 0.22, 0.20, 0.72)

		draw_rect(Rect2(r.position.x, r.position.y + 2.0, r.size.x, r.size.y), Color(0.0, 0.0, 0.0, 0.55))
		draw_rect(r, bg)
		# Metallic top catchlight & recessed bottom edge
		draw_line(r.position + Vector2(1, 1), Vector2(r.end.x - 1, r.position.y + 1), Color(1.0, 0.94, 0.82, 0.16), 1.0)
		draw_rect(r, bd, false, 2.0 if _is_active else 1.2)

		# Backlit plasma indicator strip on left edge
		var strip_a: float = 0.92 if _is_active else (0.55 if (_hovered and _can_shift) else 0.16)
		if _is_active:
			var pulse: float = 0.78 + 0.22 * sin(_anim_t * 5.0)
			draw_rect(Rect2(r.position.x + 2.0, r.position.y + 3.0, 5.0, r.size.y - 6.0), Color(col.r * 1.35, col.g * 1.35, col.b * 1.35, pulse))
			draw_rect(Rect2(r.position.x + 7.0, r.position.y + 2.0, 26.0, r.size.y - 4.0), Color(col.r, col.g, col.b, 0.16 * pulse))
		else:
			draw_rect(Rect2(r.position.x + 2.0, r.position.y + 3.0, 4.0, r.size.y - 6.0), Color(col.r, col.g, col.b, strip_a))

		# Engraved geometric element sigil
		var ic: Vector2 = Vector2(r.position.x + 20.0, r.position.y + r.size.y * 0.5)
		var ic_col: Color = col.lerp(Color.WHITE, 0.25) if _is_active else (col if _can_shift else Color("#5A564E"))
		if _elem == "kinetic":
			for k_i: int in range(2):
				var ox: float = -4.0 + float(k_i) * 5.0
				draw_polyline(PackedVector2Array([
					ic + Vector2(ox - 2.0, -5.0), ic + Vector2(ox + 3.0, 0.0), ic + Vector2(ox - 2.0, 5.0),
				]), ic_col, 2.0, true)
		elif _elem == "thermal":
			draw_colored_polygon(PackedVector2Array([
				ic + Vector2(0.0, -6.5), ic + Vector2(5.0, 0.0), ic + Vector2(3.5, 5.5),
				ic + Vector2(0.0, 6.5), ic + Vector2(-3.5, 5.5), ic + Vector2(-5.0, 0.0),
			]), ic_col)
			draw_circle(ic + Vector2(0.0, 2.0), 2.2, Color("#FFF3C4") if (_is_active or _can_shift) else Color("#302C28"))
		else:
			draw_arc(ic, 5.6, 0.3, PI * 1.85, 14, ic_col, 1.8, true)
			draw_circle(ic, 2.3, Color("#0A0D12"))
			draw_arc(ic, 2.3, 0.0, TAU, 10, ic_col, 1.0, true)

		# Crisp brass corner rivets on right
		draw_circle(Vector2(r.end.x - 4.0, r.position.y + 4.0), 1.4, Color(0.75, 0.58, 0.34, 0.7))
		draw_circle(Vector2(r.end.x - 4.0, r.end.y - 4.0), 1.4, Color(0.75, 0.58, 0.34, 0.7))

		var font: Font = UiTheme.get_ui_font()
		if font != null:
			var label_col: Color = Color("#FFF8EB") if (_is_active or _can_shift) else Color("#6E6A61")
			draw_string(font, Vector2(r.position.x + 31.0, r.position.y + r.size.y * 0.5 + 4.0), UiTheme.element_cn(_elem), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, label_col)
			# Small right keycap or cost chip
			var tag: String = "●" if _is_active else ("0" if _cost == 0 else "%dEP" % _cost)
			var tag_col: Color = col if _is_active else (UiTheme.COL_TARGET if (_cost == 0 and _can_shift) else (UiTheme.COL_GOLD if _can_shift else Color("#5A564E")))
			draw_string(font, Vector2(r.end.x - 36.0, r.position.y + r.size.y * 0.5 + 4.0), tag, HORIZONTAL_ALIGNMENT_RIGHT, 28.0, 10, tag_col)
			# Tiny corner keycap number
			draw_string(font, Vector2(r.position.x + 8.0, r.position.y + 8.5), _keycap, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(0.85, 0.80, 0.68, 0.65))
