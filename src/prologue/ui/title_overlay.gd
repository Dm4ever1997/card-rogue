class_name PrologueTitleOverlay
extends Control

signal new_game_pressed
signal continue_pressed
signal free_battle_pressed
signal settings_pressed
signal quit_pressed

var _continue_btn: Button = null
var _new_btn: Button = null
var _particles_layer: Control = null
var _emblem_holder: Control = null
var _emblem_rect: TextureRect = null
var _emblem_glow_tex: GradientTexture2D = null
var _ornament_rect: TextureRect = null
var _particles: Array[Dictionary] = []
var _t: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = PrologueTheme.build_theme()
	_build_glow_texture()
	_build_ui()


func _build_glow_texture() -> void:
	var grad: Gradient = Gradient.new()
	grad.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	grad.offsets = PackedFloat32Array([0.0, 0.28, 0.62, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.56),
		Color(1.0, 1.0, 1.0, 0.14),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	_emblem_glow_tex = GradientTexture2D.new()
	_emblem_glow_tex.width = 160
	_emblem_glow_tex.height = 160
	_emblem_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	_emblem_glow_tex.fill_from = Vector2(0.5, 0.5)
	_emblem_glow_tex.fill_to = Vector2(0.5, 0.0)
	_emblem_glow_tex.gradient = grad


func _build_ui() -> void:
	# Atmospheric backdrop combining P6 launch silhouette & P1 navy wash
	var bg_tex: TextureRect = TextureRect.new()
	bg_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_tex.texture = PrologueTheme.load_tex("map/p6_launch/background.png")
	bg_tex.modulate = Color(0.56, 0.64, 0.78, 1.0)
	bg_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg_tex)

	# Deep navy vignette veil
	var veil: ColorRect = ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.032, 0.052, 0.095, 0.70)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)

	# Ambient floating dust particles
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3981224
	for _i: int in range(36):
		_particles.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"spd": rng.randf_range(0.012, 0.038),
			"sz": rng.randf_range(1.6, 4.0),
			"ph": rng.randf_range(0.0, TAU),
		})
	_particles_layer = Control.new()
	_particles_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_particles_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_particles_layer.draw.connect(_draw_particles)
	add_child(_particles_layer)

	# Left-aligned editorial title block + vertical menu card
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 80)
	margin.add_theme_constant_override("margin_right", 80)
	margin.add_theme_constant_override("margin_top", 54)
	margin.add_theme_constant_override("margin_bottom", 54)
	add_child(margin)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 48)
	margin.add_child(hbox)

	# Left column: Bespoke Brand Emblem + Title + Ornament + Menu
	var left_vb: VBoxContainer = VBoxContainer.new()
	left_vb.custom_minimum_size = Vector2(490.0, 0.0)
	left_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	left_vb.add_theme_constant_override("separation", 12)
	hbox.add_child(left_vb)

	var eyebrow: Label = Label.new()
	eyebrow.text = "NEW ERA 398 · NIGHT CITY LEVEL 9"
	eyebrow.add_theme_font_size_override("font_size", 12)
	eyebrow.add_theme_color_override("font_color", PrologueTheme.COL_GOLD)
	left_vb.add_child(eyebrow)

	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 16)
	title_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	left_vb.add_child(title_row)

	var emblem_tex: Texture2D = PrologueTheme.load_branding("logo_emblem.png")
	if emblem_tex != null:
		_emblem_holder = Control.new()
		_emblem_holder.name = "LogoEmblemHolder"
		_emblem_holder.custom_minimum_size = Vector2(92.0, 92.0)
		_emblem_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_emblem_holder.draw.connect(_draw_emblem_glow)
		title_row.add_child(_emblem_holder)

		_emblem_rect = TextureRect.new()
		_emblem_rect.name = "LogoEmblem"
		_emblem_rect.position = Vector2(4.0, 4.0)
		_emblem_rect.size = Vector2(84.0, 84.0)
		_emblem_rect.pivot_offset = Vector2(42.0, 42.0)
		_emblem_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_emblem_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_emblem_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_emblem_rect.texture = emblem_tex
		_emblem_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_emblem_holder.add_child(_emblem_rect)

	var title_vb: VBoxContainer = VBoxContainer.new()
	title_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	title_vb.add_theme_constant_override("separation", 2)
	title_row.add_child(title_vb)

	var title_lbl: Label = Label.new()
	title_lbl.name = "TitleLabel"
	title_lbl.text = "逆熵 · 候鸟"
	title_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	title_lbl.add_theme_font_size_override("font_size", 54)
	title_lbl.add_theme_color_override("font_color", Color("#F4D382"))
	title_lbl.add_theme_color_override("font_outline_color", Color("#080D16"))
	title_lbl.add_theme_constant_override("outline_size", 5)
	title_lbl.add_theme_color_override("font_shadow_color", Color(0.84, 0.62, 0.24, 0.35))
	title_lbl.add_theme_constant_override("shadow_offset_x", 0)
	title_lbl.add_theme_constant_override("shadow_offset_y", 3)
	title_vb.add_child(title_lbl)

	var en_sub: Label = Label.new()
	en_sub.text = "NEGENTROPY : MIGRATORY BIRD"
	en_sub.add_theme_font_size_override("font_size", 11)
	en_sub.add_theme_color_override("font_color", Color("#8BB8D8"))
	title_vb.add_child(en_sub)

	var ornament_tex: Texture2D = PrologueTheme.load_branding("title_banner_ornament.png")
	if ornament_tex != null:
		_ornament_rect = TextureRect.new()
		_ornament_rect.name = "TitleBannerOrnament"
		_ornament_rect.custom_minimum_size = Vector2(384.0, 48.0)
		_ornament_rect.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_ornament_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_ornament_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_ornament_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_ornament_rect.texture = ornament_tex
		_ornament_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		left_vb.add_child(_ornament_rect)

	var sub_pill: PanelContainer = PanelContainer.new()
	sub_pill.name = "PrologueSubPill"
	sub_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var sub_sb: StyleBoxFlat = PrologueTheme.make_panel(Color(0.06, 0.10, 0.18, 0.94), PrologueTheme.COL_GOLD, 2, 6, 34, 8)
	sub_pill.add_theme_stylebox_override("panel", sub_sb)
	left_vb.add_child(sub_pill)
	_attach_brass_frame_overlay(sub_pill, true)

	var sub_lbl: Label = Label.new()
	sub_lbl.name = "PrologueSubLabel"
	sub_lbl.text = "序章 · 断光"
	sub_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	sub_lbl.add_theme_font_size_override("font_size", 19)
	sub_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	sub_pill.add_child(sub_lbl)

	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 6.0)
	left_vb.add_child(spacer)

	var menu_panel: PanelContainer = PanelContainer.new()
	menu_panel.custom_minimum_size = Vector2(360.0, 0.0)
	menu_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var menu_sb: StyleBoxFlat = PrologueTheme.make_panel(Color(0.042, 0.068, 0.115, 0.94), PrologueTheme.COL_GOLD, 2, 8, 22, 18)
	menu_sb.border_width_top = 2
	menu_sb.border_width_bottom = 3
	menu_panel.add_theme_stylebox_override("panel", menu_sb)
	left_vb.add_child(menu_panel)
	_attach_brass_frame_overlay(menu_panel, false)

	var btn_vb: VBoxContainer = VBoxContainer.new()
	btn_vb.add_theme_constant_override("separation", 10)
	menu_panel.add_child(btn_vb)

	_new_btn = Button.new()
	_new_btn.text = "开始新游戏"
	_new_btn.custom_minimum_size = Vector2(310.0, 44.0)
	PrologueTheme.style_primary_button(_new_btn)
	_new_btn.pressed.connect(func() -> void: new_game_pressed.emit())
	btn_vb.add_child(_new_btn)

	_continue_btn = Button.new()
	_continue_btn.text = "继续存档"
	_continue_btn.custom_minimum_size = Vector2(310.0, 42.0)
	_continue_btn.pressed.connect(func() -> void: continue_pressed.emit())
	btn_vb.add_child(_continue_btn)

	var battle_btn: Button = Button.new()
	battle_btn.text = "战术演练"
	battle_btn.custom_minimum_size = Vector2(310.0, 40.0)
	battle_btn.pressed.connect(func() -> void: free_battle_pressed.emit())
	btn_vb.add_child(battle_btn)

	var set_btn: Button = Button.new()
	set_btn.text = "设置"
	set_btn.custom_minimum_size = Vector2(310.0, 38.0)
	set_btn.pressed.connect(func() -> void: settings_pressed.emit())
	btn_vb.add_child(set_btn)

	var quit_btn: Button = Button.new()
	quit_btn.text = "退出"
	quit_btn.custom_minimum_size = Vector2(310.0, 38.0)
	quit_btn.pressed.connect(func() -> void: quit_pressed.emit())
	btn_vb.add_child(quit_btn)

	# Right atmospheric showcase: Hero 417 portrait anchored flush to viewport bottom (659:896 aspect -> 456x620)
	var right_box: Control = Control.new()
	right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(right_box)

	var p417: TextureRect = TextureRect.new()
	p417.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	p417.offset_left = -504.0
	p417.offset_top = -620.0
	p417.offset_right = -48.0
	p417.offset_bottom = 0.0
	p417.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p417.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p417.texture = PrologueTheme.load_portrait("417")
	p417.modulate = Color(0.95, 0.96, 1.0, 0.94)
	p417.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(p417)


func _attach_brass_frame_overlay(target: PanelContainer, compact: bool) -> void:
	# Draw directly on target's own outer PanelContainer rect (children of PanelContainer are
	# laid out inside content_margin, which would collapse L-brackets onto the inner text).
	target.set_meta("brass_frame_inset", 4.0)
	target.set_meta("brass_frame_arm", 10.0 if compact else 18.0)
	target.draw.connect(func() -> void:
		var sz: Vector2 = target.size
		if sz.x < 24.0 or sz.y < 16.0:
			return
		var w: float = sz.x
		var h: float = sz.y
		var pad: float = 4.0
		var arm: float = 10.0 if compact else 18.0
		var thick: float = 2.4 if compact else 3.2
		var col_hi: Color = Color("#F5D78A")
		var col_mid: Color = Color("#B88940")

		# Inner dark-steel recessed bevel highlight framed cleanly along outer panel
		var bevel_m: float = 5.5 if compact else 7.0
		var inner_r: Rect2 = Rect2(bevel_m, bevel_m, w - bevel_m * 2.0, h - bevel_m * 2.0)
		target.draw_rect(inner_r, Color(0.24, 0.34, 0.48, 0.34), false, 1.0)
		target.draw_line(inner_r.position, Vector2(inner_r.end.x, inner_r.position.y), Color(0.95, 0.80, 0.46, 0.36), 1.0)
		target.draw_line(Vector2(inner_r.position.x, inner_r.end.y), inner_r.end, Color(0.02, 0.03, 0.05, 0.72), 1.4)

		# Forged antique-brass L-shaped corner brackets inset 4px from outer PanelContainer frame
		# Top-left
		target.draw_line(Vector2(pad, pad + arm), Vector2(pad, pad), col_hi, thick)
		target.draw_line(Vector2(pad, pad), Vector2(pad + arm, pad), col_hi, thick)
		# Top-right
		target.draw_line(Vector2(w - pad - arm, pad), Vector2(w - pad, pad), col_hi, thick)
		target.draw_line(Vector2(w - pad, pad), Vector2(w - pad, pad + arm), col_hi, thick)
		# Bottom-left
		target.draw_line(Vector2(pad, h - pad - arm), Vector2(pad, h - pad), col_mid, thick)
		target.draw_line(Vector2(pad, h - pad), Vector2(pad + arm, h - pad), col_mid, thick)
		# Bottom-right
		target.draw_line(Vector2(w - pad - arm, h - pad), Vector2(w - pad, h - pad), col_mid, thick)
		target.draw_line(Vector2(w - pad, h - pad - arm), Vector2(w - pad, h - pad), col_mid, thick)

		var r_off: float = 9.0 if compact else 11.5
		var r_rad: float = 1.5 if compact else 2.1
		for rv: Vector2 in [
			Vector2(r_off, r_off), Vector2(w - r_off, r_off),
			Vector2(r_off, h - r_off), Vector2(w - r_off, h - r_off),
		]:
			target.draw_circle(rv, r_rad + 0.8, Color(0.05, 0.06, 0.09, 0.85))
			target.draw_circle(rv, r_rad, col_hi)
	)


func get_emblem_texture() -> Texture2D:
	return _emblem_rect.texture if _emblem_rect != null else null


func get_ornament_texture() -> Texture2D:
	return _ornament_rect.texture if _ornament_rect != null else null


func set_has_save(has_save: bool) -> void:
	if _continue_btn != null:
		_continue_btn.disabled = not has_save
		_continue_btn.text = "继续存档" if has_save else "继续存档（暂无记录）"


func grab_default_focus() -> void:
	if _continue_btn != null and not _continue_btn.disabled:
		_continue_btn.grab_focus()
	elif _new_btn != null:
		_new_btn.grab_focus()


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	for pt: Dictionary in _particles:
		pt["y"] = fposmod(float(pt["y"]) - float(pt["spd"]) * delta, 1.0)
	if _particles_layer != null:
		_particles_layer.queue_redraw()
	if _emblem_rect != null:
		var breath: float = 1.0 + 0.028 * sin(_t * 1.9)
		_emblem_rect.scale = Vector2(breath, breath)
		_emblem_rect.position.y = 4.0 + sin(_t * 1.45) * 1.8
	if _emblem_holder != null:
		_emblem_holder.queue_redraw()


func _draw_emblem_glow() -> void:
	if _emblem_holder == null or _emblem_glow_tex == null:
		return
	var sz: Vector2 = _emblem_holder.size
	var pulse_g: float = 0.24 + 0.10 * sin(_t * 1.8)
	var pulse_c: float = 0.20 + 0.09 * sin(_t * 1.8 + 1.9)
	# Dual warm-gold (left-top) & cool-cyan (right-bottom) soft radial micro-glow
	_emblem_holder.draw_texture_rect(
		_emblem_glow_tex,
		Rect2(Vector2(-24.0, -24.0), sz + Vector2(40.0, 40.0)),
		false,
		Color(0.95, 0.72, 0.30, pulse_g)
	)
	_emblem_holder.draw_texture_rect(
		_emblem_glow_tex,
		Rect2(Vector2(-12.0, -10.0), sz + Vector2(36.0, 36.0)),
		false,
		Color(0.24, 0.78, 0.98, pulse_c)
	)


func _draw_particles() -> void:
	if _particles_layer == null:
		return
	var sz: Vector2 = _particles_layer.size
	for pt: Dictionary in _particles:
		var x: float = float(pt["x"]) * sz.x + sin(_t * 0.9 + float(pt["ph"])) * 12.0
		var y: float = float(pt["y"]) * sz.y
		var r: float = float(pt["sz"])
		var a: float = 0.22 + 0.18 * sin(_t * 1.8 + float(pt["ph"]))
		_particles_layer.draw_circle(Vector2(x, y), r, Color(0.88, 0.72, 0.40, a))
