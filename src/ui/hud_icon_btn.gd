class_name HudIconBtn
extends Control

signal pressed
signal hovered_changed(entering: bool)

var _icon_kind: String = "deck" # deck | log | settings | config
var _hovered: bool = false


func _init(icon_kind: String = "deck") -> void:
	_icon_kind = icon_kind
	custom_minimum_size = Vector2(34.0, 34.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	mouse_entered.connect(func() -> void:
		_hovered = true
		hovered_changed.emit(true)
		queue_redraw()
	)
	mouse_exited.connect(func() -> void:
		_hovered = false
		hovered_changed.emit(false)
		queue_redraw()
	)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			pressed.emit()
			accept_event()
	elif event.is_action_pressed("ui_accept"):
		pressed.emit()
		accept_event()


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var r: Rect2 = Rect2(1.0, 1.0, size.x - 2.0, size.y - 2.0)
	var bg: Color = Color(0.18, 0.14, 0.09, 0.96) if _hovered else Color(0.08, 0.10, 0.14, 0.90)
	var bd: Color = UiTheme.COL_GOLD if _hovered else Color(0.55, 0.43, 0.27, 0.80)
	draw_rect(r, bg)
	draw_rect(r, bd, false, 1.8 if _hovered else 1.2)
	# Corner micro-rivets
	draw_circle(r.position + Vector2(3.5, 3.5), 1.1, Color(0.75, 0.60, 0.36, 0.7))
	draw_circle(Vector2(r.end.x - 3.5, r.position.y + 3.5), 1.1, Color(0.75, 0.60, 0.36, 0.7))
	draw_circle(Vector2(r.position.x + 3.5, r.end.y - 3.5), 1.1, Color(0.75, 0.60, 0.36, 0.7))
	draw_circle(r.end - Vector2(3.5, 3.5), 1.1, Color(0.75, 0.60, 0.36, 0.7))

	var fg: Color = Color("#FFF4D6") if _hovered else Color("#D8C7A6")
	match _icon_kind:
		"deck":
			draw_rect(Rect2(c.x - 8.0, c.y - 9.0, 12.0, 15.0), Color(0.12, 0.15, 0.20))
			draw_rect(Rect2(c.x - 8.0, c.y - 9.0, 12.0, 15.0), fg, false, 1.6)
			draw_rect(Rect2(c.x - 4.0, c.y - 6.0, 12.0, 15.0), Color(0.18, 0.14, 0.10))
			draw_rect(Rect2(c.x - 4.0, c.y - 6.0, 12.0, 15.0), UiTheme.COL_GOLD, false, 1.6)
		"log":
			draw_rect(Rect2(c.x - 7.0, c.y - 8.5, 14.0, 17.0), Color.TRANSPARENT)
			draw_rect(Rect2(c.x - 7.0, c.y - 8.5, 14.0, 17.0), fg, false, 1.6)
			for li: int in range(3):
				var ly: float = c.y - 4.0 + float(li) * 4.5
				draw_line(Vector2(c.x - 4.0, ly), Vector2(c.x + 4.0, ly), fg, 1.5)
		"settings":
			draw_arc(c, 5.2, 0.0, TAU, 16, fg, 2.2, true)
			for ti: int in range(8):
				var a: float = float(ti) * TAU / 8.0
				draw_line(c + Vector2(cos(a) * 6.0, sin(a) * 6.0), c + Vector2(cos(a) * 9.0, sin(a) * 9.0), fg, 2.4)
			draw_circle(c, 2.0, bg)
		_:
			# Return / Config sliders
			for si: int in range(3):
				var sy: float = c.y - 5.5 + float(si) * 5.5
				draw_line(Vector2(c.x - 8.0, sy), Vector2(c.x + 8.0, sy), fg, 1.5)
				var kx: float = c.x + (-3.0 if si == 0 else (4.0 if si == 1 else -1.0))
				draw_circle(Vector2(kx, sy), 2.3, UiTheme.COL_GOLD)
