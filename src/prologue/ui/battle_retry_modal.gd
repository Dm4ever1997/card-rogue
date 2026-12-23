class_name PrologueBattleRetryModal
extends Control

signal retry_requested(battle_id: String)
signal return_to_title_requested

var _battle_id: String = ""
var _title_lbl: Label = null
var _body_lbl: Label = null
var _retry_btn: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = PrologueTheme.build_theme()
	visible = false
	_build_ui()


func _build_ui() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.02, 0.04, 0.84)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(540.0, 270.0)
	panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.06, 0.075, 0.125, 0.98), PrologueTheme.COL_RED, 2, 10, 26, 22))
	center.add_child(panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.text = "核心强制接管 · 意识回滚"
	_title_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_title_lbl.add_theme_font_size_override("font_size", 24)
	_title_lbl.add_theme_color_override("font_color", PrologueTheme.COL_RED)
	vb.add_child(_title_lbl)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	vb.add_child(hb)

	var av: TextureRect = TextureRect.new()
	av.custom_minimum_size = Vector2(72.0, 72.0)
	av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	av.texture = PrologueTheme.load_avatar("418")
	hb.add_child(av)

	_body_lbl = Label.new()
	_body_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.text = "418（通讯器）：「别停。先保命，后反抗。」\n已保留全部线索、牌组与补给，将满血以同一战斗种子重试本场。"
	_body_lbl.add_theme_font_size_override("font_size", 15)
	_body_lbl.add_theme_color_override("font_color", PrologueTheme.COL_TEXT_WARM)
	hb.add_child(_body_lbl)

	var btn_hb: HBoxContainer = HBoxContainer.new()
	btn_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hb.add_theme_constant_override("separation", 14)
	vb.add_child(btn_hb)

	_retry_btn = Button.new()
	_retry_btn.text = "重试本场战斗（满血 / 同种子）"
	_retry_btn.custom_minimum_size = Vector2(260.0, 44.0)
	PrologueTheme.style_primary_button(_retry_btn)
	_retry_btn.pressed.connect(func() -> void:
		visible = false
		retry_requested.emit(_battle_id)
	)
	btn_hb.add_child(_retry_btn)

	var title_btn: Button = Button.new()
	title_btn.text = "返回标题"
	title_btn.custom_minimum_size = Vector2(130.0, 44.0)
	title_btn.pressed.connect(func() -> void:
		visible = false
		return_to_title_requested.emit()
	)
	btn_hb.add_child(title_btn)


func open_for_battle(battle_id: String, battle_name: String) -> void:
	_battle_id = battle_id
	_title_lbl.text = "核心回滚 · %s" % battle_name
	visible = true
	if _retry_btn != null:
		_retry_btn.grab_focus()
