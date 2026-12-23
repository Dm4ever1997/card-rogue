class_name PrologueConfirmModal
extends Control

signal confirmed(action_id: String)
signal cancelled(action_id: String)

var _action_id: String = ""
var _title_lbl: Label = null
var _body_lbl: Label = null
var _ok_btn: Button = null
var _cancel_btn: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = PrologueTheme.build_theme()
	visible = false
	_build_ui()


func _build_ui() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.035, 0.07, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(490.0, 220.0)
	panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.047, 0.075, 0.125, 0.98), PrologueTheme.COL_GOLD, 2, 10, 24, 20))
	center.add_child(panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_title_lbl.add_theme_font_size_override("font_size", 21)
	_title_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	vb.add_child(_title_lbl)

	_body_lbl = Label.new()
	_body_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.add_theme_font_size_override("font_size", 15)
	_body_lbl.add_theme_color_override("font_color", PrologueTheme.COL_TEXT)
	vb.add_child(_body_lbl)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 14)
	vb.add_child(hb)

	_cancel_btn = Button.new()
	_cancel_btn.text = "返回准备"
	_cancel_btn.custom_minimum_size = Vector2(140.0, 40.0)
	_cancel_btn.pressed.connect(func() -> void:
		visible = false
		cancelled.emit(_action_id)
	)
	hb.add_child(_cancel_btn)

	_ok_btn = Button.new()
	_ok_btn.text = "确认前进"
	_ok_btn.custom_minimum_size = Vector2(140.0, 40.0)
	PrologueTheme.style_primary_button(_ok_btn)
	_ok_btn.pressed.connect(func() -> void:
		visible = false
		confirmed.emit(_action_id)
	)
	hb.add_child(_ok_btn)


func open_confirm(action_id: String, title_txt: String, body_txt: String, ok_label: String = "确认", cancel_label: String = "取消") -> void:
	_action_id = action_id
	_title_lbl.text = title_txt
	_body_lbl.text = body_txt
	_ok_btn.text = ok_label
	_cancel_btn.text = cancel_label
	visible = true
	_ok_btn.grab_focus()
