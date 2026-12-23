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
var _particles: Array[Dictionary] = []
var _t: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = PrologueTheme.build_theme()
	_build_ui()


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
	veil.color = Color(0.035, 0.055, 0.10, 0.68)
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
	margin.add_theme_constant_override("margin_left", 84)
	margin.add_theme_constant_override("margin_right", 84)
	margin.add_theme_constant_override("margin_top", 72)
	margin.add_theme_constant_override("margin_bottom", 64)
	add_child(margin)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 48)
	margin.add_child(hbox)

	# Left column: Title & Menu
	var left_vb: VBoxContainer = VBoxContainer.new()
	left_vb.custom_minimum_size = Vector2(460.0, 0.0)
	left_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	left_vb.add_theme_constant_override("separation", 18)
	hbox.add_child(left_vb)

	var eyebrow: Label = Label.new()
	eyebrow.text = "NEW ERA 398 · NIGHT CITY LEVEL 9"
	eyebrow.add_theme_font_size_override("font_size", 13)
	eyebrow.add_theme_color_override("font_color", PrologueTheme.COL_GOLD)
	left_vb.add_child(eyebrow)

	# Optional Wave 2 bespoke emblem & title banner slots (renders seamlessly when present; graceful typography fallback otherwise)
	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 14)
	title_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	left_vb.add_child(title_row)

	var emblem_tex: Texture2D = PrologueTheme.load_branding("logo_emblem.png")
	if emblem_tex != null:
		var emblem_rect: TextureRect = TextureRect.new()
		emblem_rect.name = "LogoEmblem"
		emblem_rect.custom_minimum_size = Vector2(64.0, 64.0)
		emblem_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		emblem_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		emblem_rect.texture = emblem_tex
		emblem_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_row.add_child(emblem_rect)

	var title_lbl: Label = Label.new()
	title_lbl.text = "逆熵-候鸟"
	title_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	title_lbl.add_theme_font_size_override("font_size", 56)
	title_lbl.add_theme_color_override("font_color", PrologueTheme.COL_TEXT_WARM)
	title_row.add_child(title_lbl)

	var ornament_tex: Texture2D = PrologueTheme.load_branding("title_banner_ornament.png")
	if ornament_tex != null:
		var ornament_rect: TextureRect = TextureRect.new()
		ornament_rect.name = "TitleBannerOrnament"
		ornament_rect.custom_minimum_size = Vector2(360.0, 20.0)
		ornament_rect.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		ornament_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ornament_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ornament_rect.texture = ornament_tex
		ornament_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		left_vb.add_child(ornament_rect)

	var sub_pill: PanelContainer = PanelContainer.new()
	sub_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	sub_pill.add_theme_stylebox_override("panel", PrologueTheme.make_pill(Color(0.08, 0.13, 0.22, 0.90), PrologueTheme.COL_GOLD, 16, 6))
	left_vb.add_child(sub_pill)

	var sub_lbl: Label = Label.new()
	sub_lbl.text = "序章 · 断光"
	sub_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	sub_lbl.add_theme_font_size_override("font_size", 20)
	sub_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	sub_pill.add_child(sub_lbl)

	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 12.0)
	left_vb.add_child(spacer)

	var menu_panel: PanelContainer = PanelContainer.new()
	menu_panel.custom_minimum_size = Vector2(360.0, 0.0)
	menu_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	menu_panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.047, 0.075, 0.125, 0.92), PrologueTheme.COL_GOLD, 1, 10, 20, 18))
	left_vb.add_child(menu_panel)

	var btn_vb: VBoxContainer = VBoxContainer.new()
	btn_vb.add_theme_constant_override("separation", 12)
	menu_panel.add_child(btn_vb)

	_new_btn = Button.new()
	_new_btn.text = "开始新游戏"
	_new_btn.custom_minimum_size = Vector2(310.0, 46.0)
	PrologueTheme.style_primary_button(_new_btn)
	_new_btn.pressed.connect(func() -> void: new_game_pressed.emit())
	btn_vb.add_child(_new_btn)

	_continue_btn = Button.new()
	_continue_btn.text = "继续存档"
	_continue_btn.custom_minimum_size = Vector2(310.0, 44.0)
	_continue_btn.pressed.connect(func() -> void: continue_pressed.emit())
	btn_vb.add_child(_continue_btn)

	var battle_btn: Button = Button.new()
	battle_btn.text = "自由 2D 战斗演示"
	battle_btn.custom_minimum_size = Vector2(310.0, 42.0)
	battle_btn.pressed.connect(func() -> void: free_battle_pressed.emit())
	btn_vb.add_child(battle_btn)

	var set_btn: Button = Button.new()
	set_btn.text = "设置"
	set_btn.custom_minimum_size = Vector2(310.0, 40.0)
	set_btn.pressed.connect(func() -> void: settings_pressed.emit())
	btn_vb.add_child(set_btn)

	var quit_btn: Button = Button.new()
	quit_btn.text = "退出"
	quit_btn.custom_minimum_size = Vector2(310.0, 40.0)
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
