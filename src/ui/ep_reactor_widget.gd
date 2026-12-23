class_name EpReactorWidget
extends Control

var _ep: int = 4
var _ep_max: int = 4
var _fill_display: float = 1.0
var _target_fill: float = 1.0
var _element: String = "thermal"
var _in_overdrive: bool = false
var _capacitor: int = 0
var _pulse: float = 0.0

var _plasma_rect: ColorRect = null
var _plasma_mat: ShaderMaterial = null
var _bezel_rect: TextureRect = null
var _val_lbl: Label = null
var _sub_icon: TextureRect = null
var _sub_lbl: Label = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(96.0, 96.0)
	size = Vector2(96.0, 96.0)
	_build()


func _build() -> void:
	# Circular swirling HDR plasma core centered inside the brass bezel opening
	_plasma_rect = ColorRect.new()
	_plasma_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plasma_rect.anchor_left = 0.16
	_plasma_rect.anchor_top = 0.16
	_plasma_rect.anchor_right = 0.84
	_plasma_rect.anchor_bottom = 0.84
	var sh: Shader = load("res://src/shaders/ep_reactor.gdshader") as Shader
	if sh != null:
		_plasma_mat = ShaderMaterial.new()
		_plasma_mat.shader = sh
		_plasma_rect.material = _plasma_mat
	add_child(_plasma_rect)

	# Forged-iron & riveted brass reactor bezel overlay
	_bezel_rect = TextureRect.new()
	_bezel_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bezel_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bezel_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_bezel_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_bezel_rect)

	# Crisp numeric core readout
	var vb: VBoxContainer = VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", -2)
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(vb)

	_val_lbl = Label.new()
	_val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_val_lbl.text = "4/4"
	_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_val_lbl.add_theme_font_size_override("font_size", 22)
	_val_lbl.add_theme_color_override("font_color", Color("#FFF8EB"))
	_val_lbl.add_theme_color_override("font_outline_color", Color("#05070A"))
	_val_lbl.add_theme_constant_override("outline_size", 5)
	vb.add_child(_val_lbl)

	var sub_hb: HBoxContainer = HBoxContainer.new()
	sub_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	sub_hb.add_theme_constant_override("separation", 2)
	vb.add_child(sub_hb)

	_sub_icon = TextureRect.new()
	_sub_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub_icon.custom_minimum_size = Vector2(14.0, 14.0)
	_sub_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sub_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sub_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sub_icon.texture = ArtRegistry.get_icon_texture("stat_ep")
	sub_hb.add_child(_sub_icon)

	_sub_lbl = Label.new()
	_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub_lbl.text = "EP"
	_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_lbl.add_theme_font_size_override("font_size", 9)
	_sub_lbl.add_theme_color_override("font_color", UiTheme.COL_GOLD)
	_sub_lbl.add_theme_color_override("font_outline_color", Color("#05070A"))
	_sub_lbl.add_theme_constant_override("outline_size", 3)
	sub_hb.add_child(_sub_lbl)


func _ready() -> void:
	refresh_bezel()


func refresh_bezel() -> void:
	if _bezel_rect != null:
		var tex: Texture2D = ArtRegistry.get_hud_texture("hud_ep_reactor")
		_bezel_rect.texture = tex
	if _sub_icon != null:
		_sub_icon.texture = ArtRegistry.get_icon_texture("stat_ep")


func update_state(ep: int, ep_max: int, element: String, in_overdrive: bool, capacitor_ep: int, capacitor_turns: int) -> void:
	var changed_down: bool = (ep < _ep)
	_ep = ep
	_ep_max = maxi(1, ep_max)
	_element = element
	_in_overdrive = in_overdrive
	_capacitor = capacitor_ep if capacitor_turns > 0 else 0
	_target_fill = clampf(float(_ep) / float(_ep_max), 0.0, 1.0)
	if changed_down:
		_pulse = 1.0
	if _val_lbl != null:
		_val_lbl.text = "%d/%d" % [_ep, _ep_max]
		_val_lbl.add_theme_color_override("font_color", Color("#FFE8D6") if _in_overdrive else (Color("#FFF8EB") if _ep > 0 else Color("#9CA3AF")))
	if _sub_lbl != null:
		_sub_lbl.text = "电+%d" % _capacitor if _capacitor > 0 else "EP"
		_sub_lbl.add_theme_color_override("font_color", Color("#FDE68A") if _capacitor > 0 else UiTheme.COL_GOLD)
	if _plasma_mat != null:
		var col: Color = UiTheme.element_color(_element)
		_plasma_mat.set_shader_parameter("core_color", col)
		_plasma_mat.set_shader_parameter("overdrive", 1.0 if _in_overdrive else 0.0)
		_plasma_mat.set_shader_parameter("capacitor", 1.0 if _capacitor > 0 else 0.0)
		if DisplayServer.get_name() == "headless":
			_fill_display = _target_fill
			_plasma_mat.set_shader_parameter("fill_ratio", _fill_display)
	queue_redraw()


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_fill_display = lerpf(_fill_display, _target_fill, clampf(delta * 9.0, 0.0, 1.0))
	if _plasma_mat != null:
		_plasma_mat.set_shader_parameter("fill_ratio", _fill_display)
	if _pulse > 0.0:
		_pulse = maxf(0.0, _pulse - delta * 3.5)
	queue_redraw()


func _draw() -> void:
	# Soft outer ambient glow behind bezel reflecting active element / overdrive
	var c: Vector2 = size * 0.5
	var glow_col: Color = UiTheme.COL_OVERDRIVE if _in_overdrive else UiTheme.element_color(_element)
	var a: float = (0.28 if _ep > 0 else 0.06) + _pulse * 0.25
	draw_circle(c, size.x * 0.48, Color(glow_col.r, glow_col.g, glow_col.b, a * 0.35))
	draw_circle(c, size.x * 0.40, Color(0.0, 0.0, 0.0, 0.55))
	if _bezel_rect != null and _bezel_rect.texture == null:
		draw_arc(c, size.x * 0.38, 0.0, TAU, 36, UiTheme.COL_GOLD, 5.0, true)
		draw_arc(c, size.x * 0.34, 0.0, TAU, 32, Color("#242934"), 3.0, true)
