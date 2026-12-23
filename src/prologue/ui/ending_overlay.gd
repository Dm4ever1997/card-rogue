class_name PrologueEndingOverlay
extends Control

signal open_clue_board_pressed
signal return_to_title_pressed
signal free_battle_pressed

var _epilogue_lbl: Label = null
var _stats_lbl: Label = null
var _title_btn: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = PrologueTheme.build_theme()
	visible = false
	_build_ui()


func _build_ui() -> void:
	# Launch atmosphere backdrop
	var bg: TextureRect = TextureRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.texture = PrologueTheme.load_tex("map/p6_launch/background.png")
	bg.modulate = Color(0.45, 0.56, 0.72, 1.0)
	add_child(bg)

	var veil: ColorRect = ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.025, 0.045, 0.09, 0.78)
	add_child(veil)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(760.0, 520.0)
	panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.047, 0.075, 0.125, 0.96), PrologueTheme.COL_GOLD, 2, 12, 32, 26))
	center.add_child(panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)

	var eyebrow: Label = Label.new()
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eyebrow.text = "K-7 MAINTENANCE SHUTTLE · ORBITAL ASCENT"
	eyebrow.add_theme_font_size_override("font_size", 13)
	eyebrow.add_theme_color_override("font_color", PrologueTheme.COL_CYAN)
	vb.add_child(eyebrow)

	var title_lbl: Label = Label.new()
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.text = "序章《断光》 · 完"
	title_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	title_lbl.add_theme_font_size_override("font_size", 36)
	title_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	vb.add_child(title_lbl)

	var k7_hb: HBoxContainer = HBoxContainer.new()
	k7_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	k7_hb.add_theme_constant_override("separation", 24)
	vb.add_child(k7_hb)

	var k7_img: TextureRect = TextureRect.new()
	k7_img.custom_minimum_size = Vector2(210.0, 165.0)
	k7_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	k7_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	k7_img.texture = PrologueTheme.load_prop("k7_shuttle.png")
	k7_hb.add_child(k7_img)

	_epilogue_lbl = Label.new()
	_epilogue_lbl.custom_minimum_size = Vector2(420.0, 0.0)
	_epilogue_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_epilogue_lbl.text = "新历 398 年，冬。\n417 离开地球。船上七个人。\n【逆熵核心】宿主存活 · 外频信标：已记录。\n【逆熵核心】导航数据缺失。建议：继续前进。\n\n下一站：火星（本阶段未开放）"
	_epilogue_lbl.add_theme_font_size_override("font_size", 16)
	_epilogue_lbl.add_theme_color_override("font_color", PrologueTheme.COL_TEXT_WARM)
	k7_hb.add_child(_epilogue_lbl)

	var stat_panel: PanelContainer = PanelContainer.new()
	stat_panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.06, 0.10, 0.17, 0.94), PrologueTheme.COL_GOLD_DIM, 1, 8, 16, 12))
	vb.add_child(stat_panel)

	_stats_lbl = Label.new()
	_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_lbl.add_theme_font_size_override("font_size", 15)
	_stats_lbl.add_theme_color_override("font_color", PrologueTheme.COL_TEXT)
	stat_panel.add_child(_stats_lbl)

	var btn_hb: HBoxContainer = HBoxContainer.new()
	btn_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hb.add_theme_constant_override("separation", 14)
	vb.add_child(btn_hb)

	var clue_btn: Button = Button.new()
	clue_btn.text = "查看最终线索板"
	clue_btn.custom_minimum_size = Vector2(180.0, 44.0)
	clue_btn.pressed.connect(func() -> void: open_clue_board_pressed.emit())
	btn_hb.add_child(clue_btn)

	var battle_btn: Button = Button.new()
	battle_btn.text = "自由 2D 战斗演示"
	battle_btn.custom_minimum_size = Vector2(180.0, 44.0)
	battle_btn.pressed.connect(func() -> void: free_battle_pressed.emit())
	btn_hb.add_child(battle_btn)

	_title_btn = Button.new()
	_title_btn.text = "返回标题"
	_title_btn.custom_minimum_size = Vector2(160.0, 44.0)
	PrologueTheme.style_primary_button(_title_btn)
	_title_btn.pressed.connect(func() -> void: return_to_title_pressed.emit())
	btn_hb.add_child(_title_btn)


func open_ending(p_state: PrologueStateManager) -> void:
	if p_state != null:
		var mins: int = int(floor(p_state.playtime_seconds / 60.0))
		var secs: int = int(floor(p_state.playtime_seconds)) % 60
		var prog: Dictionary = p_state.get_clue_progress()
		var opt_count: int = int(p_state.is_battle_won("O01")) + int(p_state.is_battle_won("O02"))
		_stats_lbl.text = "通关统计 — 主角：%s · 同伴：%s\n用时：%02d:%02d | 线索：%d/%d | 拼合结论：%d/4\n持久牌组：%d 张 | 剩余光铸点：%d | 可选战斗：%d/2" % [
			p_state.hero_name,
			p_state.guide_name,
			mins,
			secs,
			int(prog.get("total_found", 0)),
			int(prog.get("total", 12)),
			p_state.synth_done.size(),
			p_state.deck_entries.size(),
			p_state.shards,
			opt_count,
		]
	visible = true
	if _title_btn != null:
		_title_btn.grab_focus()
