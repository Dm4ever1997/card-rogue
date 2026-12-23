class_name SettingsOverlay
extends PanelContainer

signal closed
signal shake_toggled(reduce: bool)
signal flash_toggled(reduce: bool)

var _sfx: SfxSynth = null
var _sliders: Dictionary[String, HSlider] = {}
var _pct_lbls: Dictionary[String, Label] = {}
var _shake_chk: CheckButton = null
var _flash_chk: CheckButton = null
var _close_btn: Button = null


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.03, 0.04, 0.07, 0.88), Color.TRANSPARENT, 0, 0, 24, 24))
	visible = false
	z_index = 90
	_build_ui()


func bind_audio(sfx: SfxSynth) -> void:
	_sfx = sfx
	if _sfx != null:
		for key: String in ["Master", "SFX", "Ambience", "UI"]:
			if _sliders.has(key):
				var v: float = _sfx.get_bus_slider(StringName(key))
				_sliders[key].set_value_no_signal(v * 100.0)
				_pct_lbls[key].text = "%d%%" % int(roundf(v * 100.0))


func sync_accessibility(reduce_shake: bool, reduce_flash: bool) -> void:
	_shake_chk.set_pressed_no_signal(reduce_shake)
	_flash_chk.set_pressed_no_signal(reduce_flash)


func open_overlay() -> void:
	visible = true
	_close_btn.grab_focus()


func close_overlay() -> void:
	visible = false
	closed.emit()


func _build_ui() -> void:
	var center: CenterContainer = CenterContainer.new()
	add_child(center)

	var box: PanelContainer = PanelContainer.new()
	box.custom_minimum_size = Vector2(460.0, 0.0)
	box.add_theme_stylebox_override("panel", UiTheme.make_forge_panel(0.96, UiTheme.COL_GOLD, 10, 22, 18))
	center.add_child(box)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	box.add_child(vb)

	var title: Label = Label.new()
	title.text = "系统设置与快捷键"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", UiTheme.COL_GOLD)
	vb.add_child(title)

	var bus_rows: Array[Array] = [
		["Master", "总音量 (Master)"],
		["SFX", "战斗音效 (SFX)"],
		["Ambience", "工业底噪 (Ambience)"],
		["UI", "界面交互 (UI)"],
	]
	for pair: Array in bus_rows:
		var bkey: String = str(pair[0])
		var blbl: String = str(pair[1])
		var hb: HBoxContainer = HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		vb.add_child(hb)

		var l: Label = Label.new()
		l.text = blbl
		l.custom_minimum_size = Vector2(150.0, 0.0)
		l.add_theme_font_size_override("font_size", 13)
		hb.add_child(l)

		var sl: HSlider = HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 100.0
		sl.value = 80.0
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.value_changed.connect(func(v: float) -> void:
			_pct_lbls[bkey].text = "%d%%" % int(roundf(v))
			if _sfx != null:
				_sfx.set_bus_slider(StringName(bkey), v / 100.0)
		)
		hb.add_child(sl)
		_sliders[bkey] = sl

		var pl: Label = Label.new()
		pl.text = "80%"
		pl.custom_minimum_size = Vector2(44.0, 0.0)
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pl.add_theme_font_size_override("font_size", 12)
		pl.add_theme_color_override("font_color", UiTheme.COL_MUTED)
		hb.add_child(pl)
		_pct_lbls[bkey] = pl

	vb.add_child(HSeparator.new())

	_shake_chk = CheckButton.new()
	_shake_chk.text = "减弱屏幕震动与顿帧 (Reduce Shake)"
	_shake_chk.toggled.connect(func(on: bool) -> void: shake_toggled.emit(on))
	vb.add_child(_shake_chk)

	_flash_chk = CheckButton.new()
	_flash_chk.text = "减弱狂暴闪烁边缘 (Reduce Flash)"
	_flash_chk.toggled.connect(func(on: bool) -> void: flash_toggled.emit(on))
	vb.add_child(_flash_chk)

	var hk_panel: PanelContainer = PanelContainer.new()
	hk_panel.add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.05, 0.07, 0.10, 0.90), UiTheme.COL_BORDER_DIM, 1, 6, 12, 8))
	vb.add_child(hk_panel)
	var hk_lbl: Label = Label.new()
	hk_lbl.text = "快捷键：1 / 2 / 3 切主元素   ·   E 结束/确认回合   ·   Esc / 右键 取消\nD 查阅完整牌组   ·   L 战斗结算日志   ·   悬停卡牌放大并显示分支与词条"
	hk_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hk_lbl.add_theme_font_size_override("font_size", 11)
	hk_lbl.add_theme_color_override("font_color", UiTheme.COL_MUTED)
	hk_panel.add_child(hk_lbl)

	_close_btn = Button.new()
	_close_btn.text = "完成并返回 (Esc)"
	_close_btn.custom_minimum_size = Vector2(0.0, 38.0)
	_close_btn.pressed.connect(close_overlay)
	vb.add_child(_close_btn)
