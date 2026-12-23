class_name PileViewerOverlay
extends PanelContainer

signal closed
signal card_picked(payload: Dictionary)
signal card_hovered_def(card_id: String, mutations: Array[String], anchor_rect: Rect2, entering: bool)

var _title_lbl: Label = null
var _count_lbl: Label = null
var _grid: GridContainer = null
var _close_btn: Button = null
var _picker_mode: bool = false
var _gd: GameData = null


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_stylebox_override("panel", UiTheme.make_box(Color(0.03, 0.04, 0.07, 0.90), Color.TRANSPARENT, 0, 0, 36, 28))
	visible = false
	z_index = 80
	_build_ui()


func _build_ui() -> void:
	var box: PanelContainer = PanelContainer.new()
	box.add_theme_stylebox_override("panel", UiTheme.make_forge_panel(0.96, UiTheme.COL_BORDER, 10, 18, 14))
	add_child(box)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	box.add_child(vb)

	var hdr: HBoxContainer = HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	vb.add_child(hdr)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 18)
	_title_lbl.add_theme_color_override("font_color", UiTheme.COL_GOLD)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_title_lbl)

	_count_lbl = Label.new()
	_count_lbl.add_theme_font_size_override("font_size", 13)
	_count_lbl.add_theme_color_override("font_color", UiTheme.COL_MUTED)
	hdr.add_child(_count_lbl)

	_close_btn = Button.new()
	_close_btn.text = "关闭 (Esc)"
	_close_btn.custom_minimum_size = Vector2(104.0, 34.0)
	_close_btn.pressed.connect(close_overlay)
	hdr.add_child(_close_btn)

	var sc: ScrollContainer = ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(sc)

	_grid = GridContainer.new()
	_grid.columns = 6
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_grid)


func open_view(title: String, entries: Array, gd: GameData, sort_by_cost: bool = false) -> void:
	_picker_mode = false
	_gd = gd
	_populate(title, entries, sort_by_cost, false)


func open_picker(title: String, entries: Array, gd: GameData) -> void:
	_picker_mode = true
	_gd = gd
	_populate(title, entries, false, true)


func _populate(title: String, entries: Array, sort_by_cost: bool, pickable: bool) -> void:
	for ch: Node in _grid.get_children():
		ch.queue_free()

	var list: Array = entries.duplicate()
	if sort_by_cost and _gd != null:
		list.sort_custom(func(a: Variant, b: Variant) -> bool:
			var da: Dictionary = a as Dictionary
			var db: Dictionary = b as Dictionary
			var ca: int = int(roundf(float(_gd.get_card(str(da.get("card_id", ""))).get("cost", 0))))
			var cb: int = int(roundf(float(_gd.get_card(str(db.get("card_id", ""))).get("cost", 0))))
			if ca != cb:
				return ca < cb
			return str(da.get("card_id", "")) < str(db.get("card_id", ""))
		)

	_title_lbl.text = title
	_count_lbl.text = "共 %d 张%s" % [list.size(), "（点击选择）" if pickable else "（悬停放大）"]

	for entry_var: Variant in list:
		var entry: Dictionary = entry_var as Dictionary
		var cid: String = str(entry.get("card_id", ""))
		var muts: Array[String] = []
		for mv: Variant in (entry.get("mutations", []) as Array):
			muts.append(str(mv))
		var tile: Control = _build_mini_card(cid, muts, entry, pickable)
		_grid.add_child(tile)

	visible = true
	_close_btn.grab_focus()


func _build_mini_card(card_id: String, muts: Array[String], payload: Dictionary, pickable: bool) -> Control:
	var cdef: Dictionary = _gd.get_card(card_id) if _gd != null else {}
	var ft: String = ArtRegistry.get_frame_type_for_card(cdef)
	var sockets: Dictionary = ArtRegistry.get_frame_sockets(ft)

	var wrap_box: VBoxContainer = VBoxContainer.new()
	wrap_box.add_theme_constant_override("separation", 4)
	wrap_box.custom_minimum_size = Vector2(150.0, 224.0 if not pickable else 254.0)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(146.0, 219.0)
	card.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	wrap_box.add_child(card)

	var rc: Control = Control.new()
	rc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(rc)

	var bg: ColorRect = ColorRect.new()
	bg.color = Color("#0B0E14")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_norm_rect(bg, Rect2(0.065, 0.065, 0.870, 0.870))
	rc.add_child(bg)

	var art_h: Control = Control.new()
	art_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_h.clip_contents = true
	_apply_norm_rect(art_h, sockets["cavity"] as Rect2)
	rc.add_child(art_h)

	var art_r: TextureRect = TextureRect.new()
	art_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art_r.texture = ArtRegistry.get_card_texture(card_id)
	art_r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art_h.add_child(art_r)

	var fr: TextureRect = TextureRect.new()
	fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fr.stretch_mode = TextureRect.STRETCH_SCALE
	fr.texture = ArtRegistry.get_card_frame_texture(ft)
	fr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rc.add_child(fr)

	var cost_l: Label = Label.new()
	cost_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_l.text = str(int(roundf(float(cdef.get("cost", 0)))))
	cost_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cost_l.add_theme_font_size_override("font_size", 16)
	cost_l.add_theme_color_override("font_color", Color("#FFF8EB"))
	cost_l.add_theme_color_override("font_outline_color", Color("#05070A"))
	cost_l.add_theme_constant_override("outline_size", 4)
	_apply_norm_rect(cost_l, sockets["cost"] as Rect2)
	rc.add_child(cost_l)

	var name_l: Label = Label.new()
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_l.text = str(cdef.get("name", card_id))
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_l.clip_text = true
	name_l.add_theme_font_size_override("font_size", 11)
	name_l.add_theme_color_override("font_color", Color("#F7F1E3"))
	name_l.add_theme_color_override("font_outline_color", Color("#05070A"))
	name_l.add_theme_constant_override("outline_size", 3)
	_apply_norm_rect(name_l, sockets["name"] as Rect2)
	rc.add_child(name_l)

	var d_lbl: Label = Label.new()
	d_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d_lbl.text = UiTheme.format_card_compact_desc(cdef)
	if not muts.is_empty() and _gd != null:
		var m_names: Array[String] = []
		for mid: String in muts:
			m_names.append("★" + str(_gd.get_mutation(mid).get("name", mid)))
		d_lbl.text += "\n" + " ".join(m_names)
	d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	d_lbl.add_theme_font_size_override("font_size", 8)
	d_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT)
	_apply_norm_rect(d_lbl, sockets["desc"] as Rect2)
	rc.add_child(d_lbl)

	card.mouse_entered.connect(func() -> void:
		card_hovered_def.emit(card_id, muts, card.get_global_rect(), true)
	)
	card.mouse_exited.connect(func() -> void:
		card_hovered_def.emit(card_id, muts, card.get_global_rect(), false)
	)
	card.gui_input.connect(func(ev: InputEvent) -> void:
		if pickable and ev is InputEventMouseButton:
			var mb: InputEventMouseButton = ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				card_hovered_def.emit(card_id, muts, card.get_global_rect(), false)
				card_picked.emit(payload)
				close_overlay()
	)

	if pickable:
		var pick_btn: Button = Button.new()
		pick_btn.text = "选择此卡"
		pick_btn.custom_minimum_size = Vector2(0.0, 26.0)
		pick_btn.add_theme_font_size_override("font_size", 11)
		pick_btn.pressed.connect(func() -> void:
			card_hovered_def.emit(card_id, muts, card.get_global_rect(), false)
			card_picked.emit(payload)
			close_overlay()
		)
		wrap_box.add_child(pick_btn)

	return wrap_box


func _apply_norm_rect(ctrl: Control, r: Rect2) -> void:
	ctrl.anchor_left = r.position.x
	ctrl.anchor_top = r.position.y
	ctrl.anchor_right = r.end.x
	ctrl.anchor_bottom = r.end.y
	ctrl.offset_left = 0.0
	ctrl.offset_top = 0.0
	ctrl.offset_right = 0.0
	ctrl.offset_bottom = 0.0


func close_overlay() -> void:
	visible = false
	closed.emit()
