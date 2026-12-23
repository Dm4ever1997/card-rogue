class_name PrologueClueBoard
extends Control

signal closed
signal synth_succeeded(synth_id: String, result_text: String, question: String)
signal synth_failed
signal tutorial_skipped

const CATEGORIES: Array[Dictionary] = [
	{ "id": "all", "label": "全部" },
	{ "id": "father", "label": "父亲" },
	{ "id": "fan", "label": "凡恩" },
	{ "id": "city", "label": "夜城" },
	{ "id": "tech", "label": "技术" },
]

var _state: PrologueStateManager = null
var _data: PrologueData = null
var _tutorial_mode: bool = false
var _active_category: String = "all"
var _selected_clue_id: String = ""
var _slots: Array[String] = ["", "", ""]

var _header_lbl: Label = null
var _progress_lbl: Label = null
var _tutorial_banner: PanelContainer = null
var _cat_btns: Dictionary[String, Button] = {}
var _clue_grid: GridContainer = null
var _slot_btns: Array[Button] = []
var _synth_btn: Button = null
var _clear_btn: Button = null
var _status_lbl: Label = null
var _detail_title: Label = null
var _detail_meta: Label = null
var _detail_body: Label = null
var _conclusions_vb: VBoxContainer = null
var _questions_vb: VBoxContainer = null
var _close_btn: Button = null


class DraggableClueButton:
	extends Button
	var clue_id: String = ""

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if disabled or clue_id == "":
			return null
		var preview: Label = Label.new()
		preview.text = text
		preview.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
		set_drag_preview(preview)
		return { "clue_id": clue_id }


class DropSlotButton:
	extends Button
	signal clue_dropped(slot_index: int, clue_id: String)
	var slot_index: int = 0

	func _can_drop_data(_at_position: Vector2, drag_data: Variant) -> bool:
		return typeof(drag_data) == TYPE_DICTIONARY and (drag_data as Dictionary).has("clue_id")

	func _drop_data(_at_position: Vector2, drag_data: Variant) -> void:
		if typeof(drag_data) == TYPE_DICTIONARY:
			var cid: String = str((drag_data as Dictionary).get("clue_id", ""))
			if cid != "":
				clue_dropped.emit(slot_index, cid)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = PrologueTheme.build_theme()
	visible = false
	_build_ui()


func _build_ui() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.035, 0.07, 0.84)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var frame: PanelContainer = PanelContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 34.0
	frame.offset_right = -34.0
	frame.offset_top = 24.0
	frame.offset_bottom = -24.0
	frame.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.047, 0.075, 0.125, 0.98), PrologueTheme.COL_GOLD, 2, 10, 18, 14))
	add_child(frame)

	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 10)
	frame.add_child(root_vb)

	# Header bar
	var header_hb: HBoxContainer = HBoxContainer.new()
	header_hb.add_theme_constant_override("separation", 14)
	root_vb.add_child(header_hb)

	_header_lbl = Label.new()
	_header_lbl.text = "记录板 · 线索拼合"
	_header_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_header_lbl.add_theme_font_size_override("font_size", 22)
	_header_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	header_hb.add_child(_header_lbl)

	_progress_lbl = Label.new()
	_progress_lbl.text = "必得 0/8 · 补充 0/4"
	_progress_lbl.add_theme_font_size_override("font_size", 14)
	_progress_lbl.add_theme_color_override("font_color", PrologueTheme.COL_CYAN)
	header_hb.add_child(_progress_lbl)

	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_hb.add_child(sp)

	_close_btn = Button.new()
	_close_btn.text = "关闭 [Tab / Esc]"
	_close_btn.pressed.connect(_on_close_pressed)
	header_hb.add_child(_close_btn)

	# Tutorial banner (S01 guided mode)
	_tutorial_banner = PanelContainer.new()
	_tutorial_banner.visible = false
	_tutorial_banner.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.08, 0.14, 0.24, 0.96), PrologueTheme.COL_GOLD_BRIGHT, 1, 8, 12, 8))
	root_vb.add_child(_tutorial_banner)

	var tb_hb: HBoxContainer = HBoxContainer.new()
	tb_hb.add_theme_constant_override("separation", 12)
	_tutorial_banner.add_child(tb_hb)

	var tb_lbl: Label = Label.new()
	tb_lbl.text = "【418 引导教学】点击或拖拽 C01（312号封条）+ C03（逆熵核心）+ C04（回收优先级）进入下方 3 个拼合槽，点击「拼合」得出结论 S01。"
	tb_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tb_lbl.add_theme_font_size_override("font_size", 14)
	tb_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	tb_hb.add_child(tb_lbl)

	var skip_btn: Button = Button.new()
	skip_btn.text = "跳过教学"
	skip_btn.pressed.connect(skip_tutorial)
	tb_hb.add_child(skip_btn)

	# Main 3-column body
	var body_hb: HBoxContainer = HBoxContainer.new()
	body_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hb.add_theme_constant_override("separation", 14)
	root_vb.add_child(body_hb)

	# Column 1: Category tabs + clue cards + synthesis workbench
	var left_vb: VBoxContainer = VBoxContainer.new()
	left_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vb.size_flags_stretch_ratio = 1.45
	left_vb.add_theme_constant_override("separation", 10)
	body_hb.add_child(left_vb)

	var cat_hb: HBoxContainer = HBoxContainer.new()
	cat_hb.add_theme_constant_override("separation", 8)
	left_vb.add_child(cat_hb)
	for c: Dictionary in CATEGORIES:
		var cid: String = str(c["id"])
		var cbtn: Button = Button.new()
		cbtn.text = str(c["label"])
		cbtn.toggle_mode = true
		cbtn.pressed.connect(func() -> void:
			_active_category = cid
			_rebuild_clue_cards()
		)
		cat_hb.add_child(cbtn)
		_cat_btns[cid] = cbtn

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_vb.add_child(scroll)

	_clue_grid = GridContainer.new()
	_clue_grid.columns = 3
	_clue_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clue_grid.add_theme_constant_override("h_separation", 8)
	_clue_grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_clue_grid)

	# 3-slot synthesis workbench
	var synth_panel: PanelContainer = PanelContainer.new()
	synth_panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.06, 0.10, 0.17, 0.96), PrologueTheme.COL_GOLD, 1, 8, 12, 10))
	left_vb.add_child(synth_panel)

	var synth_vb: VBoxContainer = VBoxContainer.new()
	synth_vb.add_theme_constant_override("separation", 8)
	synth_panel.add_child(synth_vb)

	var sw_hdr: HBoxContainer = HBoxContainer.new()
	synth_vb.add_child(sw_hdr)
	var sw_lbl: Label = Label.new()
	sw_lbl.text = "拼合工作台（点击线索入槽，或直接拖拽到槽位；点击槽位取出）"
	sw_lbl.add_theme_font_size_override("font_size", 13)
	sw_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD)
	sw_hdr.add_child(sw_lbl)

	var slot_hb: HBoxContainer = HBoxContainer.new()
	slot_hb.add_theme_constant_override("separation", 10)
	synth_vb.add_child(slot_hb)

	_slot_btns = []
	for si: int in range(3):
		var sb: DropSlotButton = DropSlotButton.new()
		sb.slot_index = si
		sb.custom_minimum_size = Vector2(150.0, 52.0)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.text = "槽位 %d（空）" % (si + 1)
		sb.pressed.connect(func() -> void: clear_slot(si))
		sb.clue_dropped.connect(func(idx: int, cid: String) -> void: set_slot(idx, cid))
		slot_hb.add_child(sb)
		_slot_btns.append(sb)

	var act_hb: HBoxContainer = HBoxContainer.new()
	act_hb.add_theme_constant_override("separation", 10)
	synth_vb.add_child(act_hb)

	_status_lbl = Label.new()
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.text = "放入 3 条相关线索尝试拼合。"
	_status_lbl.add_theme_font_size_override("font_size", 13)
	_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_MUTED)
	act_hb.add_child(_status_lbl)

	_clear_btn = Button.new()
	_clear_btn.text = "清空"
	_clear_btn.pressed.connect(clear_all_slots)
	act_hb.add_child(_clear_btn)

	_synth_btn = Button.new()
	_synth_btn.text = "拼合验证"
	_synth_btn.custom_minimum_size = Vector2(124.0, 38.0)
	PrologueTheme.style_primary_button(_synth_btn)
	_synth_btn.pressed.connect(attempt_current_synth)
	act_hb.add_child(_synth_btn)

	# Column 2: Selected clue detail + Conclusions + Unsolved Questions
	var right_vb: VBoxContainer = VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.size_flags_stretch_ratio = 1.0
	right_vb.add_theme_constant_override("separation", 10)
	body_hb.add_child(right_vb)

	var detail_panel: PanelContainer = PanelContainer.new()
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.size_flags_stretch_ratio = 1.0
	detail_panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.06, 0.095, 0.16, 0.96), PrologueTheme.COL_GOLD_DIM, 1, 8, 14, 12))
	right_vb.add_child(detail_panel)

	var det_vb: VBoxContainer = VBoxContainer.new()
	det_vb.add_theme_constant_override("separation", 6)
	detail_panel.add_child(det_vb)

	_detail_title = Label.new()
	_detail_title.text = "选中一条已获得线索查看原文"
	_detail_title.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_detail_title.add_theme_font_size_override("font_size", 17)
	_detail_title.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	det_vb.add_child(_detail_title)

	_detail_meta = Label.new()
	_detail_meta.add_theme_font_size_override("font_size", 12)
	_detail_meta.add_theme_color_override("font_color", PrologueTheme.COL_CYAN)
	det_vb.add_child(_detail_meta)

	var det_scroll: ScrollContainer = ScrollContainer.new()
	det_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	det_vb.add_child(det_scroll)

	_detail_body = Label.new()
	_detail_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_body.add_theme_font_size_override("font_size", 14)
	_detail_body.add_theme_color_override("font_color", PrologueTheme.COL_TEXT)
	det_scroll.add_child(_detail_body)

	var cq_panel: PanelContainer = PanelContainer.new()
	cq_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cq_panel.size_flags_stretch_ratio = 1.05
	cq_panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.055, 0.09, 0.155, 0.96), PrologueTheme.COL_GOLD_DIM, 1, 8, 12, 10))
	right_vb.add_child(cq_panel)

	var cq_scroll: ScrollContainer = ScrollContainer.new()
	cq_panel.add_child(cq_scroll)

	var cq_vb: VBoxContainer = VBoxContainer.new()
	cq_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cq_vb.add_theme_constant_override("separation", 8)
	cq_scroll.add_child(cq_vb)

	var con_hdr: Label = Label.new()
	con_hdr.text = "已拼合结论（S01–S04）"
	con_hdr.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	con_hdr.add_theme_font_size_override("font_size", 15)
	con_hdr.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	cq_vb.add_child(con_hdr)

	_conclusions_vb = VBoxContainer.new()
	_conclusions_vb.add_theme_constant_override("separation", 6)
	cq_vb.add_child(_conclusions_vb)

	var q_hdr: Label = Label.new()
	q_hdr.text = "未解问题"
	q_hdr.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	q_hdr.add_theme_font_size_override("font_size", 15)
	q_hdr.add_theme_color_override("font_color", PrologueTheme.COL_CYAN)
	cq_vb.add_child(q_hdr)

	_questions_vb = VBoxContainer.new()
	_questions_vb.add_theme_constant_override("separation", 4)
	cq_vb.add_child(_questions_vb)


func open_board(p_state: PrologueStateManager, p_data: PrologueData, tutorial_mode: bool = false) -> void:
	_state = p_state
	_data = p_data
	_tutorial_mode = tutorial_mode
	_active_category = "all"
	_slots = ["", "", ""]
	_selected_clue_id = ""
	_tutorial_banner.visible = tutorial_mode
	_header_lbl.text = "记录板 · 首次拼合教学（S01）" if tutorial_mode else "记录板 · 线索拼合"
	_status_lbl.text = "放入 C01 + C03 + C04 拼合第一条结论。" if tutorial_mode else "放入 3 条相关线索尝试拼合。"
	_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT if tutorial_mode else PrologueTheme.COL_MUTED)
	refresh_view()
	visible = true
	if _close_btn != null:
		_close_btn.grab_focus()


func is_tutorial_mode() -> bool:
	return _tutorial_mode


func skip_tutorial() -> void:
	if _state != null:
		_state.set_flag("clue_tutorial_skipped", true)
	_tutorial_mode = false
	_tutorial_banner.visible = false
	_header_lbl.text = "记录板 · 线索拼合"
	tutorial_skipped.emit()
	refresh_view()


func refresh_view() -> void:
	if _state == null or _data == null:
		return
	var prog: Dictionary = _state.get_clue_progress()
	_progress_lbl.text = "必得 %d/%d · 补充 %d/%d" % [
		int(prog.get("required_found", 0)),
		int(prog.get("required_total", 8)),
		int(prog.get("optional_found", 0)),
		int(prog.get("optional_total", 4)),
	]
	_rebuild_clue_cards()
	_refresh_slot_buttons()
	_refresh_conclusions_and_questions()
	if _selected_clue_id != "":
		_show_clue_detail(_selected_clue_id)


func _rebuild_clue_cards() -> void:
	for k: String in _cat_btns.keys():
		_cat_btns[k].set_pressed_no_signal(k == _active_category)
	for ch: Node in _clue_grid.get_children():
		ch.queue_free()
	if _state == null or _data == null:
		return
	for cid: String in _data.clue_order:
		var cdef: Dictionary = _data.get_clue(cid)
		if _tutorial_mode and not ["C01", "C03", "C04"].has(cid):
			continue
		if not _tutorial_mode and _active_category != "all" and str(cdef.get("category", "")) != _active_category:
			continue
		var owned: bool = _state.has_clue(cid)
		var btn: DraggableClueButton = DraggableClueButton.new()
		btn.clue_id = cid
		btn.custom_minimum_size = Vector2(180.0, 66.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var accent: Color = Color(str(cdef.get("color", "#D4A853")))
		if owned:
			var in_slot: bool = _slots.has(cid)
			btn.text = "%s · %s%s" % [cid, str(cdef.get("title", "")), " [已入槽]" if in_slot else ""]
			var sb: StyleBoxFlat = PrologueTheme.make_button(
				Color("#223452") if in_slot else PrologueTheme.COL_NAVY_CARD,
				PrologueTheme.COL_GOLD_BRIGHT if in_slot else accent,
				6, 10, 8
			)
			sb.border_width_left = 4
			btn.add_theme_stylebox_override("normal", sb)
			btn.add_theme_color_override("font_color", PrologueTheme.COL_TEXT_WARM)
			btn.pressed.connect(func() -> void: _on_clue_card_clicked(cid))
		else:
			btn.text = "%s · 未发现\n（%s）" % [cid, "必得" if bool(cdef.get("required", false)) else "补充"]
			btn.disabled = true
			var sb_u: StyleBoxFlat = PrologueTheme.make_button(Color("#0D1422"), Color("#2A364B"), 6, 10, 8)
			sb_u.border_width_left = 4
			btn.add_theme_stylebox_override("disabled", sb_u)
		_clue_grid.add_child(btn)


func _on_clue_card_clicked(cid: String) -> void:
	_selected_clue_id = cid
	_show_clue_detail(cid)
	place_clue_in_next_slot(cid)


func place_clue_in_next_slot(cid: String) -> bool:
	if _state == null or not _state.has_clue(cid):
		return false
	if _slots.has(cid):
		return true
	for i: int in range(_slots.size()):
		if _slots[i] == "":
			_slots[i] = cid
			_refresh_slot_buttons()
			_rebuild_clue_cards()
			return true
	return false


func set_slot(slot_idx: int, cid: String) -> bool:
	if slot_idx < 0 or slot_idx >= _slots.size() or _state == null or not _state.has_clue(cid):
		return false
	for i: int in range(_slots.size()):
		if _slots[i] == cid:
			_slots[i] = ""
	_slots[slot_idx] = cid
	_selected_clue_id = cid
	_show_clue_detail(cid)
	_refresh_slot_buttons()
	_rebuild_clue_cards()
	return true


func clear_slot(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= _slots.size():
		return
	_slots[slot_idx] = ""
	_refresh_slot_buttons()
	_rebuild_clue_cards()


func clear_all_slots() -> void:
	_slots = ["", "", ""]
	_refresh_slot_buttons()
	_rebuild_clue_cards()


func _refresh_slot_buttons() -> void:
	for i: int in range(_slot_btns.size()):
		var cid: String = _slots[i]
		if cid == "":
			_slot_btns[i].text = "槽位 %d（空）" % (i + 1)
			_slot_btns[i].add_theme_stylebox_override("normal", PrologueTheme.make_button(Color("#0C1422"), PrologueTheme.COL_GOLD_DIM, 6, 8, 6))
		else:
			var title: String = str(_data.get_clue(cid).get("title", cid)) if _data != null else cid
			_slot_btns[i].text = "%s · %s" % [cid, title]
			_slot_btns[i].add_theme_stylebox_override("normal", PrologueTheme.make_button(Color("#1F3354"), PrologueTheme.COL_GOLD_BRIGHT, 6, 8, 6))


func attempt_current_synth() -> Dictionary:
	if _state == null:
		return { "ok": false, "reason": "no_state" }
	var chosen: Array[String] = []
	for cid: String in _slots:
		if cid != "":
			chosen.append(cid)
	if chosen.size() < 3:
		_status_lbl.text = "需要放满 3 条线索才能拼合。"
		_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_AMBER)
		synth_failed.emit()
		return { "ok": false, "reason": "incomplete_slots" }
	var res: Dictionary = _state.attempt_synth(chosen)
	if bool(res.get("ok", false)):
		var sid: String = str(res.get("synth_id", ""))
		var rtxt: String = str(res.get("result_text", ""))
		var qtxt: String = str(res.get("question", ""))
		_status_lbl.text = "拼合成功：%s — 已解锁未解问题「%s」" % [sid, qtxt]
		_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GREEN)
		if _tutorial_mode and sid == "S01":
			_tutorial_mode = false
			_tutorial_banner.visible = false
			_header_lbl.text = "记录板 · 线索拼合"
		clear_all_slots()
		_refresh_conclusions_and_questions()
		synth_succeeded.emit(sid, rtxt, qtxt)
	else:
		_status_lbl.text = "这三条线索无法直接拼出结论，已重置槽位。"
		_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_RED)
		clear_all_slots()
		synth_failed.emit()
	return res


func _show_clue_detail(cid: String) -> void:
	if _data == null or _state == null or not _state.has_clue(cid):
		return
	var cdef: Dictionary = _data.get_clue(cid)
	_detail_title.text = "%s · %s" % [cid, str(cdef.get("title", ""))]
	var kind_str: String = "必得线索" if bool(cdef.get("required", false)) else "可选补充记录"
	_detail_meta.text = "%s · 来源：%s" % [kind_str, str(cdef.get("source_hint", ""))]
	_detail_body.text = str(cdef.get("text", ""))


func _refresh_conclusions_and_questions() -> void:
	for ch: Node in _conclusions_vb.get_children():
		ch.queue_free()
	for ch2: Node in _questions_vb.get_children():
		ch2.queue_free()
	if _state == null or _data == null:
		return

	var has_any_question: bool = false
	for sid: String in _data.synth_order:
		var rec: Dictionary = _data.get_synth(sid)
		var done: bool = _state.synth_done.has(sid)
		var card: PanelContainer = PanelContainer.new()
		card.add_theme_stylebox_override("panel", PrologueTheme.make_panel(
			Color(0.08, 0.14, 0.23, 0.96) if done else Color(0.05, 0.08, 0.13, 0.85),
			PrologueTheme.COL_GOLD if done else Color("#2A364B"),
			1, 6, 10, 6
		))
		_conclusions_vb.add_child(card)
		var lbl: Label = Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 13)
		if done:
			lbl.text = "[%s · %s]\n%s" % [sid, str(rec.get("title", "")), str(rec.get("result_text", ""))]
			lbl.add_theme_color_override("font_color", PrologueTheme.COL_TEXT_WARM)
			var ql: Label = Label.new()
			ql.text = "？ %s" % str(rec.get("question", ""))
			ql.add_theme_font_size_override("font_size", 14)
			ql.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
			_questions_vb.add_child(ql)
			has_any_question = true
		else:
			lbl.text = "[%s] 未拼合（需要 3 条线索）" % sid
			lbl.add_theme_color_override("font_color", PrologueTheme.COL_MUTED)
		card.add_child(lbl)

	if not has_any_question:
		var q_def: Label = Label.new()
		q_def.text = "？ 为什么是 417？（完成拼合 S01 解锁）"
		q_def.add_theme_font_size_override("font_size", 13)
		q_def.add_theme_color_override("font_color", PrologueTheme.COL_MUTED)
		_questions_vb.add_child(q_def)


func _on_close_pressed() -> void:
	if _tutorial_mode and _state != null and not _state.is_flag_true("clue_tutorial_done"):
		_state.set_flag("clue_tutorial_skipped", true)
	visible = false
	closed.emit()


func _unhandled_input(ev: InputEvent) -> void:
	if not visible:
		return
	if ev is InputEventKey:
		var ke: InputEventKey = ev as InputEventKey
		if ke.pressed and not ke.echo and (ke.keycode == KEY_TAB or ke.keycode == KEY_ESCAPE):
			get_viewport().set_input_as_handled()
			_on_close_pressed()
