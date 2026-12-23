class_name PrologueTerminalPuzzle
extends Control

signal puzzle_solved(result: Dictionary)
signal closed
signal key_pressed_sfx
signal error_sfx

var _state: PrologueStateManager = null
var _code: String = ""
var _error_count: int = 0

var _code_lbl: Label = null
var _status_lbl: Label = null
var _log_lbl: Label = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = PrologueTheme.build_theme()
	visible = false
	_build_ui()


func _build_ui() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.03, 0.03, 0.84)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	# Retro CRT phosphor-green industrial terminal casing
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(560.0, 500.0)
	panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(PrologueTheme.COL_CRT_BG, PrologueTheme.COL_CRT_BORDER, 2, 10, 24, 20))
	center.add_child(panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)

	var hdr: HBoxContainer = HBoxContainer.new()
	vb.add_child(hdr)

	var title: Label = Label.new()
	title.text = "OLD-TERM // K-7 船坞载具绑定终端"
	title.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", PrologueTheme.COL_CRT_TEXT)
	hdr.add_child(title)

	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(sp)

	var close_btn: Button = Button.new()
	close_btn.text = "退出 [Esc]"
	close_btn.pressed.connect(_close)
	hdr.add_child(close_btn)

	# CRT screen readout
	var crt_box: PanelContainer = PanelContainer.new()
	crt_box.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color("#030D0B"), PrologueTheme.COL_CRT_BORDER, 1, 6, 14, 12))
	vb.add_child(crt_box)

	var crt_vb: VBoxContainer = VBoxContainer.new()
	crt_vb.add_theme_constant_override("separation", 6)
	crt_box.add_child(crt_vb)

	_log_lbl = Label.new()
	_log_lbl.text = "> [载具绑定] 请输入宿主编号\n> 提示：312 号工程 · 第七号载体\n> 状态：等待验证..."
	_log_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_lbl.add_theme_font_size_override("font_size", 15)
	_log_lbl.add_theme_color_override("font_color", PrologueTheme.COL_CRT_TEXT)
	crt_vb.add_child(_log_lbl)

	_code_lbl = Label.new()
	_code_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_lbl.text = "_  _  _"
	_code_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_code_lbl.add_theme_font_size_override("font_size", 32)
	_code_lbl.add_theme_color_override("font_color", Color("#98FFD0"))
	crt_vb.add_child(_code_lbl)

	_status_lbl = Label.new()
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.text = "支持鼠标按键或实体键盘数字输入"
	_status_lbl.add_theme_font_size_override("font_size", 13)
	_status_lbl.add_theme_color_override("font_color", Color("#5AA686"))
	vb.add_child(_status_lbl)

	# 3x4 keypad
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	vb.add_child(grid)

	var keys: Array[String] = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "清空", "0", "确认"]
	for k: String in keys:
		var btn: Button = Button.new()
		btn.text = k
		btn.custom_minimum_size = Vector2(118.0, 46.0)
		if k == "确认":
			btn.add_theme_stylebox_override("normal", PrologueTheme.make_button(Color("#0E3B2C"), PrologueTheme.COL_CRT_TEXT, 6, 10, 6))
			btn.add_theme_color_override("font_color", Color("#B7FFE0"))
			btn.pressed.connect(submit_password)
		elif k == "清空":
			btn.add_theme_stylebox_override("normal", PrologueTheme.make_button(Color("#24191F"), PrologueTheme.COL_RED, 6, 10, 6))
			btn.pressed.connect(clear_code)
		else:
			btn.add_theme_stylebox_override("normal", PrologueTheme.make_button(Color("#0A201B"), PrologueTheme.COL_CRT_BORDER, 6, 10, 6))
			btn.add_theme_color_override("font_color", PrologueTheme.COL_CRT_TEXT)
			btn.pressed.connect(func() -> void: append_digit(k))
		grid.add_child(btn)


func open_terminal(p_state: PrologueStateManager) -> void:
	_state = p_state
	_code = ""
	_error_count = 0
	if _state != null and _state.is_flag_true("p5_terminal_unlocked"):
		_log_lbl.text = "> [已解锁] 宿主 417 验证通过\n> C08 第七号载体记录 与 C10 312最后留言 已同步至记录板。"
		_code = "417"
		_status_lbl.text = "K-7 船位闸锁已解除。"
		_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_CRT_TEXT)
	else:
		_log_lbl.text = "> [载具绑定] 请输入宿主编号\n> 提示：312 号工程 · 第七号载体\n> 状态：等待验证..."
		_status_lbl.text = "支持鼠标按键或实体键盘数字输入"
		_status_lbl.add_theme_color_override("font_color", Color("#5AA686"))
	_refresh_code_label()
	visible = true


func append_digit(d: String) -> void:
	if _code.length() >= 6:
		return
	_code += d
	key_pressed_sfx.emit()
	_refresh_code_label()


func backspace() -> void:
	if _code.length() > 0:
		_code = _code.left(_code.length() - 1)
		key_pressed_sfx.emit()
		_refresh_code_label()


func clear_code() -> void:
	_code = ""
	key_pressed_sfx.emit()
	_refresh_code_label()


func submit_password(override_code: String = "") -> Dictionary:
	if override_code != "":
		_code = override_code
	if _state == null:
		return { "ok": false, "reason": "no_state" }
	var res: Dictionary = _state.solve_p5_terminal(_code)
	if bool(res.get("ok", false)):
		_log_lbl.text = "> [验证通过] 宿主：417 · 第七号载体\n> 已读取：C08 第七号载体记录 / C10 312 的最后留言\n> K-7 泊位闸锁已解除。"
		_status_lbl.text = "解锁成功！"
		_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_CRT_TEXT)
		visible = false
		puzzle_solved.emit(res)
	else:
		_error_count += 1
		_code = ""
		_refresh_code_label()
		error_sfx.emit()
		if _error_count >= 3:
			_status_lbl.text = "密码错误。418 提示：417，你自己的编号。"
		else:
			_status_lbl.text = "校验失败，输入已清空。（提示：你的编号）"
		_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_RED)
	return res


func _refresh_code_label() -> void:
	if _code_lbl == null:
		return
	if _code == "":
		_code_lbl.text = "_  _  _"
	else:
		var chars: Array[String] = []
		for i: int in range(_code.length()):
			chars.append(_code.substr(i, 1))
		_code_lbl.text = "  ".join(chars)


func _close() -> void:
	visible = false
	closed.emit()


func _unhandled_input(ev: InputEvent) -> void:
	if not visible:
		return
	if ev is InputEventKey:
		var ke: InputEventKey = ev as InputEventKey
		if not ke.pressed or ke.echo:
			return
		if ke.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_close()
		elif ke.keycode == KEY_BACKSPACE:
			get_viewport().set_input_as_handled()
			backspace()
		elif ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER:
			get_viewport().set_input_as_handled()
			submit_password()
		elif ke.keycode >= KEY_0 and ke.keycode <= KEY_9:
			get_viewport().set_input_as_handled()
			append_digit(str(ke.keycode - KEY_0))
		elif ke.keycode >= KEY_KP_0 and ke.keycode <= KEY_KP_9:
			get_viewport().set_input_as_handled()
			append_digit(str(ke.keycode - KEY_KP_0))
