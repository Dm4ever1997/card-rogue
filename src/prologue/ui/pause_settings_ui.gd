class_name ProloguePauseSettingsModal
extends Control

signal closed
signal return_to_title_requested
signal text_speed_changed(chars_per_sec: float)
signal arrow_toggled(enabled: bool)

var _audio: PrologueAudio = null
var _show_pause_section: bool = true

var _title_lbl: Label = null
var _close_btn: Button = null
var _status_panel: PanelContainer = null
var _core_lbl: Label = null
var _supplies_lbl: Label = null
var _deck_lbl: Label = null
var _return_btn: Button = null

var _master_slider: HSlider = null
var _bgm_slider: HSlider = null
var _sfx_slider: HSlider = null
var _amb_slider: HSlider = null
var _master_pct_lbl: Label = null
var _bgm_pct_lbl: Label = null
var _sfx_pct_lbl: Label = null
var _amb_pct_lbl: Label = null
var _mute_chk: CheckButton = null
var _arrow_chk: CheckButton = null
var _speed_opt: OptionButton = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = PrologueTheme.build_theme()
	visible = false
	_build_ui()
	if _audio != null:
		bind_audio(_audio)


func _build_ui() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.035, 0.07, 0.80)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(780.0, 500.0)
	panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.047, 0.075, 0.125, 0.98), PrologueTheme.COL_GOLD, 2, 10, 22, 18))
	center.add_child(panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)

	var hdr: HBoxContainer = HBoxContainer.new()
	vb.add_child(hdr)

	_title_lbl = Label.new()
	_title_lbl.text = "暂停菜单 · 状态与设置"
	_title_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	hdr.add_child(_title_lbl)

	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(sp)

	_close_btn = Button.new()
	_close_btn.text = "继续 [Esc]"
	PrologueTheme.style_primary_button(_close_btn)
	_close_btn.pressed.connect(_close)
	hdr.add_child(_close_btn)

	var body_hb: HBoxContainer = HBoxContainer.new()
	body_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hb.add_theme_constant_override("separation", 14)
	vb.add_child(body_hb)

	# Left: Deck / Core / Modules / Supplies status panel
	_status_panel = PanelContainer.new()
	_status_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.06, 0.095, 0.16, 0.95), PrologueTheme.COL_GOLD_DIM, 1, 8, 14, 12))
	body_hb.add_child(_status_panel)

	var st_vb: VBoxContainer = VBoxContainer.new()
	st_vb.add_theme_constant_override("separation", 8)
	_status_panel.add_child(st_vb)

	var st_hdr: Label = Label.new()
	st_hdr.text = "当前携带状态"
	st_hdr.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	st_hdr.add_theme_font_size_override("font_size", 16)
	st_hdr.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	st_vb.add_child(st_hdr)

	_core_lbl = Label.new()
	_core_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_core_lbl.add_theme_font_size_override("font_size", 14)
	st_vb.add_child(_core_lbl)

	_supplies_lbl = Label.new()
	_supplies_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_supplies_lbl.add_theme_font_size_override("font_size", 14)
	_supplies_lbl.add_theme_color_override("font_color", PrologueTheme.COL_CYAN)
	st_vb.add_child(_supplies_lbl)

	var deck_scroll: ScrollContainer = ScrollContainer.new()
	deck_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	st_vb.add_child(deck_scroll)

	_deck_lbl = Label.new()
	_deck_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deck_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_deck_lbl.add_theme_font_size_override("font_size", 13)
	_deck_lbl.add_theme_color_override("font_color", PrologueTheme.COL_TEXT)
	deck_scroll.add_child(_deck_lbl)

	# Right: Audio & gameplay settings
	var set_panel: PanelContainer = PanelContainer.new()
	set_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	set_panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.06, 0.095, 0.16, 0.95), PrologueTheme.COL_GOLD_DIM, 1, 8, 14, 12))
	body_hb.add_child(set_panel)

	var set_vb: VBoxContainer = VBoxContainer.new()
	set_vb.add_theme_constant_override("separation", 10)
	set_panel.add_child(set_vb)

	var set_hdr: Label = Label.new()
	set_hdr.text = "音频与体验设置"
	set_hdr.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	set_hdr.add_theme_font_size_override("font_size", 16)
	set_hdr.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	set_vb.add_child(set_hdr)

	var m_row: Array = _add_slider_row(set_vb, "主音量", 0.85, func(v: float) -> void:
		if _audio != null:
			_audio.set_master_volume(v)
	)
	_master_slider = m_row[0] as HSlider
	_master_pct_lbl = m_row[1] as Label

	var b_row: Array = _add_slider_row(set_vb, "背景音乐", 0.80, func(v: float) -> void:
		if _audio != null:
			_audio.set_bgm_volume(v)
	)
	_bgm_slider = b_row[0] as HSlider
	_bgm_pct_lbl = b_row[1] as Label

	var s_row: Array = _add_slider_row(set_vb, "交互音效", 0.85, func(v: float) -> void:
		if _audio != null:
			_audio.set_sfx_volume(v)
	)
	_sfx_slider = s_row[0] as HSlider
	_sfx_pct_lbl = s_row[1] as Label

	var a_row: Array = _add_slider_row(set_vb, "环境氛围", 0.60, func(v: float) -> void:
		if _audio != null:
			_audio.set_ambience_volume(v)
	)
	_amb_slider = a_row[0] as HSlider
	_amb_pct_lbl = a_row[1] as Label

	_mute_chk = CheckButton.new()
	_mute_chk.text = "全局静音"
	_mute_chk.toggled.connect(func(on: bool) -> void:
		if _audio != null:
			_audio.set_muted(on)
	)
	set_vb.add_child(_mute_chk)

	_arrow_chk = CheckButton.new()
	_arrow_chk.text = "显示屏幕边缘目标方向指引"
	_arrow_chk.button_pressed = true
	_arrow_chk.toggled.connect(func(on: bool) -> void: arrow_toggled.emit(on))
	set_vb.add_child(_arrow_chk)

	var spd_hb: HBoxContainer = HBoxContainer.new()
	spd_hb.add_theme_constant_override("separation", 10)
	set_vb.add_child(spd_hb)

	var spd_lbl: Label = Label.new()
	spd_lbl.text = "对话文字速度"
	spd_lbl.add_theme_font_size_override("font_size", 14)
	spd_hb.add_child(spd_lbl)

	_speed_opt = OptionButton.new()
	_speed_opt.add_item("慢（28 字/秒）", 0)
	_speed_opt.add_item("中（48 字/秒）", 1)
	_speed_opt.add_item("快（88 字/秒）", 2)
	_speed_opt.add_item("瞬显", 3)
	_speed_opt.selected = 1
	_speed_opt.item_selected.connect(func(idx: int) -> void:
		var rates: Array[float] = [28.0, 48.0, 88.0, 999.0]
		text_speed_changed.emit(rates[clampi(idx, 0, rates.size() - 1)])
	)
	spd_hb.add_child(_speed_opt)

	var foot: HBoxContainer = HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	vb.add_child(foot)

	# Sleek keyboard shortcut quick-reference strip in footer
	var key_pill: PanelContainer = PanelContainer.new()
	key_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	key_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	key_pill.add_theme_stylebox_override("panel", PrologueTheme.make_pill(Color(0.06, 0.095, 0.16, 0.86), PrologueTheme.COL_GOLD_DIM, 14, 6))
	foot.add_child(key_pill)

	var key_lbl: Label = Label.new()
	key_lbl.text = "WASD 移动  /  E 交互  /  M 地图  /  Tab 线索  /  Esc 菜单"
	key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_lbl.add_theme_font_size_override("font_size", 12)
	key_lbl.add_theme_color_override("font_color", PrologueTheme.COL_MUTED)
	key_pill.add_child(key_lbl)

	_return_btn = Button.new()
	_return_btn.text = "保存并返回标题"
	PrologueTheme.style_danger_button(_return_btn)
	_return_btn.pressed.connect(func() -> void:
		visible = false
		return_to_title_requested.emit()
	)
	foot.add_child(_return_btn)


func _add_slider_row(parent: VBoxContainer, label_txt: String, init_val: float, cb: Callable) -> Array:
	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	parent.add_child(hb)

	var lbl: Label = Label.new()
	lbl.text = label_txt
	lbl.custom_minimum_size = Vector2(88.0, 0.0)
	lbl.add_theme_font_size_override("font_size", 14)
	hb.add_child(lbl)

	var sl: HSlider = HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = init_val
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(sl)

	var pct_lbl: Label = Label.new()
	pct_lbl.text = "%d%%" % int(roundf(init_val * 100.0))
	pct_lbl.custom_minimum_size = Vector2(44.0, 0.0)
	pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	pct_lbl.add_theme_font_size_override("font_size", 13)
	pct_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	hb.add_child(pct_lbl)

	sl.value_changed.connect(func(v: float) -> void:
		pct_lbl.text = "%d%%" % int(roundf(v * 100.0))
		cb.call(v)
	)
	return [sl, pct_lbl]


func bind_audio(audio: PrologueAudio) -> void:
	_audio = audio
	if _audio != null and _master_slider != null:
		_master_slider.set_value_no_signal(_audio.master_volume)
		if _master_pct_lbl != null:
			_master_pct_lbl.text = "%d%%" % int(roundf(_audio.master_volume * 100.0))
		if _bgm_slider != null:
			_bgm_slider.set_value_no_signal(_audio.bgm_volume)
		if _bgm_pct_lbl != null:
			_bgm_pct_lbl.text = "%d%%" % int(roundf(_audio.bgm_volume * 100.0))
		_sfx_slider.set_value_no_signal(_audio.sfx_volume)
		if _sfx_pct_lbl != null:
			_sfx_pct_lbl.text = "%d%%" % int(roundf(_audio.sfx_volume * 100.0))
		_amb_slider.set_value_no_signal(_audio.ambience_volume)
		if _amb_pct_lbl != null:
			_amb_pct_lbl.text = "%d%%" % int(roundf(_audio.ambience_volume * 100.0))
		_mute_chk.set_pressed_no_signal(_audio.muted)


func open_menu(p_state: PrologueStateManager, gd: GameData, in_game: bool) -> void:
	_show_pause_section = in_game
	_status_panel.visible = in_game
	_return_btn.visible = in_game
	_title_lbl.text = "暂停菜单 · 状态与设置" if in_game else "系统设置"
	if _close_btn != null:
		_close_btn.text = "继续 [Esc]" if in_game else "返回 [Esc]"
	if in_game and p_state != null:
		var mods_str: String = "无"
		if not p_state.modules.is_empty():
			var mod_names: Array[String] = []
			for mid: String in p_state.modules:
				var mdef: Dictionary = gd.get_module(mid) if gd != null else {}
				mod_names.append(str(mdef.get("name", mid)))
			mods_str = "、".join(mod_names)
		_core_lbl.text = "核心：%s · 模块：%s\n主角：%s · 同伴：%s" % [p_state.core_id, mods_str, p_state.hero_name, p_state.guide_name]
		_supplies_lbl.text = "光铸点：%d | 氧气罐：%d/2 | 燃料棒：%d/4 | 生物材料：%d/1" % [
			p_state.shards,
			int(p_state.supplies.get("oxygen", 0)),
			int(p_state.supplies.get("fuel", 0)),
			int(p_state.supplies.get("biomaterial", 0)),
		]
		var counts: Dictionary[String, int] = {}
		for entry: Dictionary in p_state.deck_entries:
			var cid: String = str(entry.get("card_id", ""))
			counts[cid] = int(counts.get(cid, 0)) + 1
		var lines: Array[String] = ["当前持久牌组（共 %d 张）：" % p_state.deck_entries.size()]
		for cid: String in counts.keys():
			var cdef: Dictionary = gd.get_card(cid) if gd != null else {}
			lines.append(" · %s ×%d" % [str(cdef.get("name", cid)), int(counts[cid])])
		_deck_lbl.text = "\n".join(lines)
	visible = true


func _close() -> void:
	visible = false
	closed.emit()


func _unhandled_input(ev: InputEvent) -> void:
	if not visible:
		return
	if ev is InputEventKey:
		var ke: InputEventKey = ev as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_close()
