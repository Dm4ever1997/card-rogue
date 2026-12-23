class_name OverloadBoilerBar
extends Control

var _fill_display: float = 0.0
var _target_fill: float = 0.0
var _in_overdrive: bool = false
var _is_critical: bool = false
var _tube_rect: ColorRect = null
var _tube_mat: ShaderMaterial = null
var _icon_rect: TextureRect = null
var _pct_lbl: Label = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(154.0, 26.0)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_build()


func _build() -> void:
	_tube_rect = ColorRect.new()
	_tube_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tube_rect.anchor_left = 0.16
	_tube_rect.anchor_right = 0.96
	_tube_rect.anchor_top = 0.20
	_tube_rect.anchor_bottom = 0.80
	var sh: Shader = load("res://src/shaders/overload_tube.gdshader") as Shader
	if sh != null:
		_tube_mat = ShaderMaterial.new()
		_tube_mat.shader = sh
		_tube_rect.material = _tube_mat
	add_child(_tube_rect)

	_icon_rect = TextureRect.new()
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_rect.position = Vector2(2.0, 2.0)
	_icon_rect.size = Vector2(22.0, 22.0)
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_icon_rect.texture = ArtRegistry.get_icon_texture("stat_overload")
	add_child(_icon_rect)

	_pct_lbl = Label.new()
	_pct_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pct_lbl.text = "0%"
	_pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pct_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pct_lbl.anchor_left = 0.16
	_pct_lbl.anchor_right = 0.96
	_pct_lbl.anchor_top = 0.0
	_pct_lbl.anchor_bottom = 1.0
	_pct_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_pct_lbl.add_theme_font_size_override("font_size", 11)
	_pct_lbl.add_theme_color_override("font_color", Color("#FFF8EB"))
	_pct_lbl.add_theme_color_override("font_outline_color", Color("#040508"))
	_pct_lbl.add_theme_constant_override("outline_size", 4)
	add_child(_pct_lbl)


func update_overload(overload_val: int, in_overdrive: bool, is_critical: bool) -> void:
	_target_fill = clampf(float(overload_val) / 10000.0, 0.0, 1.0)
	_in_overdrive = in_overdrive
	_is_critical = is_critical
	var pct: int = int(floor(float(overload_val) / 100.0))
	if in_overdrive:
		_pct_lbl.text = "狂暴 ×2 / -1费"
		_pct_lbl.add_theme_color_override("font_color", Color("#FFF5EB"))
	elif is_critical or _target_fill >= 0.55:
		_pct_lbl.text = "临界 %d%%" % pct if is_critical else "过载 %d%%" % pct
		_pct_lbl.add_theme_color_override("font_color", Color("#FFFBEB"))
	else:
		_pct_lbl.text = "过载 %d%%" % pct
		_pct_lbl.add_theme_color_override("font_color", Color("#F3EBDC"))
	if _tube_mat != null:
		_tube_mat.set_shader_parameter("overdrive", 1.0 if in_overdrive else 0.0)
		if DisplayServer.get_name() == "headless":
			_fill_display = _target_fill
			_tube_mat.set_shader_parameter("fill_ratio", _fill_display)
	queue_redraw()


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_fill_display = lerpf(_fill_display, _target_fill, clampf(delta * 8.0, 0.0, 1.0))
	if _tube_mat != null:
		_tube_mat.set_shader_parameter("fill_ratio", _fill_display)


func _draw() -> void:
	var x0: float = 24.0
	var r: Rect2 = Rect2(x0, 4.0, size.x - x0 - 2.0, size.y - 8.0)
	var bd: Color = UiTheme.COL_OVERDRIVE if _in_overdrive else (UiTheme.COL_CRITICAL if _is_critical else Color(0.60, 0.46, 0.28, 0.90))
	# Brass frame & riveted end-caps wrapping the glass boiler tube
	draw_rect(r, bd, false, 2.0)
	draw_rect(Rect2(x0 - 2.0, 2.0, 7.0, size.y - 4.0), Color("#6E5434"))
	draw_rect(Rect2(x0 - 2.0, 2.0, 7.0, size.y - 4.0), Color("#B89156"), false, 1.0)
	draw_rect(Rect2(size.x - 7.0, 2.0, 7.0, size.y - 4.0), Color("#6E5434"))
	draw_rect(Rect2(size.x - 7.0, 2.0, 7.0, size.y - 4.0), Color("#B89156"), false, 1.0)
	draw_circle(Vector2(x0 + 1.5, 6.0), 1.3, Color("#FDE68A"))
	draw_circle(Vector2(x0 + 1.5, size.y - 6.0), 1.3, Color("#FDE68A"))
	draw_circle(Vector2(size.x - 3.5, 6.0), 1.3, Color("#FDE68A"))
	draw_circle(Vector2(size.x - 3.5, size.y - 6.0), 1.3, Color("#FDE68A"))
	# High-contrast dark obsidian capsule backing behind text when fill >= 55% or overdrive
	if _target_fill >= 0.55 or _in_overdrive:
		var cap_w: float = minf(r.size.x - 12.0, 96.0 if _in_overdrive else 72.0)
		var cap_h: float = 16.0
		var cap_r: Rect2 = Rect2(r.position.x + (r.size.x - cap_w) * 0.5, (size.y - cap_h) * 0.5, cap_w, cap_h)
		var cap_sb: StyleBoxFlat = UiTheme.make_box(Color(0.04, 0.05, 0.08, 0.88), bd.lerp(Color.WHITE, 0.25), 1, 7, 0, 0)
		draw_style_box(cap_sb, cap_r)
