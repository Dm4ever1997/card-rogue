class_name PrologueNameInputModal
extends Control

signal name_confirmed(role: String, final_name: String)

var _role: String = "hero"
var _default_name: String = "江渡"
var _title_lbl: Label = null
var _desc_lbl: Label = null
var _input: LineEdit = null
var _confirm_btn: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = PrologueTheme.build_theme()
	visible = false
	_build_ui()


func _build_ui() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.035, 0.07, 0.74)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(460.0, 230.0)
	panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.047, 0.075, 0.125, 0.98), PrologueTheme.COL_GOLD, 2, 10, 26, 22))
	center.add_child(panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	vb.add_child(_title_lbl)

	_desc_lbl = Label.new()
	_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_desc_lbl.add_theme_font_size_override("font_size", 14)
	_desc_lbl.add_theme_color_override("font_color", PrologueTheme.COL_MUTED)
	vb.add_child(_desc_lbl)

	_input = LineEdit.new()
	_input.custom_minimum_size = Vector2(0.0, 44.0)
	_input.max_length = 16
	_input.text_submitted.connect(func(_t: String) -> void: submit())
	vb.add_child(_input)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 12)
	vb.add_child(hb)

	var def_btn: Button = Button.new()
	def_btn.text = "使用默认名"
	def_btn.pressed.connect(func() -> void:
		_input.text = _default_name
		submit()
	)
	hb.add_child(def_btn)

	_confirm_btn = Button.new()
	_confirm_btn.text = "确认"
	_confirm_btn.custom_minimum_size = Vector2(140.0, 40.0)
	PrologueTheme.style_primary_button(_confirm_btn)
	_confirm_btn.pressed.connect(submit)
	hb.add_child(_confirm_btn)


func open_for_role(role: String, default_name: String) -> void:
	_role = role
	_default_name = default_name
	if role == "hero":
		_title_lbl.text = "你叫什么名字？"
		_desc_lbl.text = "为 417 输入名字（留空默认：%s）" % default_name
	else:
		_title_lbl.text = "你还记得我的名字吗？"
		_desc_lbl.text = "为 418 输入名字（留空默认：%s）" % default_name
	_input.placeholder_text = default_name
	_input.text = default_name
	visible = true
	_input.grab_focus()


func submit() -> String:
	var raw: String = _input.text.strip_edges() if _input != null else ""
	var chosen: String = raw if raw != "" else _default_name
	visible = false
	name_confirmed.emit(_role, chosen)
	return chosen
