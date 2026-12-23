class_name PrologueShopRecoveryModal
extends Control

signal item_purchased(card_id: String, price: int)
signal clues_recovered(clue_ids: Array[String])
signal closed

var _mode: String = "shop" # "shop" | "recovery"
var _state: PrologueStateManager = null
var _data: PrologueData = null
var _gd: GameData = null

var _title_lbl: Label = null
var _balance_lbl: Label = null
var _content_vb: VBoxContainer = null
var _status_lbl: Label = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = PrologueTheme.build_theme()
	visible = false
	_build_ui()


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
	hdr.add_theme_constant_override("separation", 14)
	vb.add_child(hdr)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	hdr.add_child(_title_lbl)

	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(sp)

	_balance_lbl = Label.new()
	_balance_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_balance_lbl.add_theme_font_size_override("font_size", 16)
	_balance_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	hdr.add_child(_balance_lbl)

	var close_btn: Button = Button.new()
	close_btn.text = "关闭 [Esc]"
	close_btn.pressed.connect(_close)
	hdr.add_child(close_btn)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	_content_vb = VBoxContainer.new()
	_content_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vb.add_theme_constant_override("separation", 10)
	scroll.add_child(_content_vb)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_CYAN)
	vb.add_child(_status_lbl)


func open_shop(p_state: PrologueStateManager, p_data: PrologueData, gd: GameData) -> void:
	_mode = "shop"
	_state = p_state
	_data = p_data
	_gd = gd
	_title_lbl.text = "黑市仓 · 固定光铸点兑换"
	_status_lbl.text = "固定 4 张卡牌，每张限购一次，不随机刷新。"
	_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_MUTED)
	refresh_view()
	visible = true


func open_recovery(p_state: PrologueStateManager, p_data: PrologueData) -> void:
	_mode = "recovery"
	_state = p_state
	_data = p_data
	_title_lbl.text = "7 号 · 数据回收终端"
	_status_lbl.text = "可免费补回序章中遗漏的可选补充线索（C05 / C09 / C11 / C12）。"
	_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_CYAN)
	refresh_view()
	visible = true


func refresh_view() -> void:
	for ch: Node in _content_vb.get_children():
		ch.queue_free()
	if _state == null or _data == null:
		return
	if _mode == "shop":
		_balance_lbl.text = "当前光铸点：%d" % _state.shards
		_build_shop_rows()
	else:
		_balance_lbl.text = "已收集线索：%d / 12" % _state.clues_found.size()
		_build_recovery_rows()


func _build_shop_rows() -> void:
	for cid: String in _data.shop_order:
		var item: Dictionary = _data.get_shop_item(cid)
		var price: int = int(roundf(float(item.get("price", 0))))
		var owned: bool = _state.shop_bought.has(cid)
		var cdef: Dictionary = _gd.get_card(cid) if _gd != null else {}
		var cname: String = str(cdef.get("name", item.get("name", cid)))
		var cdesc: String = str(cdef.get("desc", ""))
		var ccost: int = int(roundf(float(cdef.get("cost", 0))))

		var row_panel: PanelContainer = PanelContainer.new()
		row_panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(
			Color(0.06, 0.10, 0.17, 0.94) if not owned else Color(0.05, 0.08, 0.13, 0.85),
			PrologueTheme.COL_GOLD if not owned else Color("#33445E"),
			1, 8, 12, 10
		))
		_content_vb.add_child(row_panel)

		var hb: HBoxContainer = HBoxContainer.new()
		hb.add_theme_constant_override("separation", 14)
		row_panel.add_child(hb)

		var art: TextureRect = TextureRect.new()
		art.custom_minimum_size = Vector2(72.0, 72.0)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.texture = ArtRegistry.get_card_texture(cid)
		hb.add_child(art)

		var info_vb: VBoxContainer = VBoxContainer.new()
		info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_vb.add_theme_constant_override("separation", 4)
		hb.add_child(info_vb)

		var nm_lbl: Label = Label.new()
		nm_lbl.text = "%s  （%d EP）" % [cname, ccost]
		nm_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
		nm_lbl.add_theme_font_size_override("font_size", 17)
		nm_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT if not owned else PrologueTheme.COL_MUTED)
		info_vb.add_child(nm_lbl)

		var ds_lbl: Label = Label.new()
		ds_lbl.text = cdesc
		ds_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ds_lbl.add_theme_font_size_override("font_size", 13)
		ds_lbl.add_theme_color_override("font_color", PrologueTheme.COL_TEXT)
		info_vb.add_child(ds_lbl)

		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(142.0, 44.0)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if owned:
			btn.text = "已拥有"
			btn.disabled = true
		elif _state.shards < price:
			btn.text = "%d 光铸点（不足）" % price
			btn.disabled = true
		else:
			btn.text = "兑换 (%d)" % price
			PrologueTheme.style_primary_button(btn)
			btn.pressed.connect(func() -> void: buy_card(cid))
		hb.add_child(btn)


func buy_card(card_id: String) -> Dictionary:
	if _state == null:
		return { "ok": false, "reason": "no_state" }
	var res: Dictionary = _state.buy_shop_card(card_id)
	if bool(res.get("ok", false)):
		_status_lbl.text = "兑换成功！已加入持久牌组（剩余光铸点：%d）。" % _state.shards
		_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GREEN)
		item_purchased.emit(card_id, int(res.get("price", 0)))
	else:
		_status_lbl.text = "无法兑换：%s" % str(res.get("reason", ""))
		_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_RED)
	refresh_view()
	return res


func _build_recovery_rows() -> void:
	var missing: Array[String] = _state.get_missing_recoverable_clues()
	if missing.is_empty():
		var ok_lbl: Label = Label.new()
		ok_lbl.text = "7 号：「你手里的比我多。四条可选补充记录已经全部找齐，没有遗漏。」"
		ok_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ok_lbl.add_theme_font_size_override("font_size", 16)
		ok_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GREEN)
		_content_vb.add_child(ok_lbl)
		return

	for cid: String in missing:
		var cdef: Dictionary = _data.get_clue(cid)
		var card: PanelContainer = PanelContainer.new()
		card.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.06, 0.10, 0.17, 0.94), PrologueTheme.COL_CYAN, 1, 8, 12, 10))
		_content_vb.add_child(card)
		var lbl: Label = Label.new()
		lbl.text = "[可回收] %s · %s\n原来源：%s" % [cid, str(cdef.get("title", "")), str(cdef.get("source_hint", ""))]
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", PrologueTheme.COL_TEXT_WARM)
		card.add_child(lbl)

	var rec_btn: Button = Button.new()
	rec_btn.text = "免费回收全部遗漏记录（%d 条）" % missing.size()
	rec_btn.custom_minimum_size = Vector2(280.0, 44.0)
	PrologueTheme.style_primary_button(rec_btn)
	rec_btn.pressed.connect(recover_all_missing)
	_content_vb.add_child(rec_btn)


func recover_all_missing() -> Array[String]:
	if _state == null:
		return []
	var recovered: Array[String] = _state.recover_missing_optional_clues()
	if not recovered.is_empty():
		_status_lbl.text = "已回收 %d 条遗漏线索：%s" % [recovered.size(), ", ".join(recovered)]
		_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GREEN)
		clues_recovered.emit(recovered)
	refresh_view()
	return recovered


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
