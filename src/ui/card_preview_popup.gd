class_name CardPreviewPopup
extends Control

const CARD_W: float = 216.0
const CARD_H: float = 324.0
const SIDE_W: float = 236.0

var _hbox: HBoxContainer = null
var _card_root: Control = null
var _art_holder: Control = null
var _art_rect: TextureRect = null
var _frame_rect: TextureRect = null
var _cost_lbl: Label = null
var _name_lbl: Label = null
var _desc_holder: Control = null
var _stat_lbl: Label = null
var _desc_lbl: Label = null
var _mut_lbl: Label = null
var _side_panel: PanelContainer = null
var _side_vb: VBoxContainer = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 35
	visible = false
	_build_ui()


func _apply_norm_rect(ctrl: Control, r: Rect2) -> void:
	ctrl.anchor_left = r.position.x
	ctrl.anchor_top = r.position.y
	ctrl.anchor_right = r.end.x
	ctrl.anchor_bottom = r.end.y
	ctrl.offset_left = 0.0
	ctrl.offset_top = 0.0
	ctrl.offset_right = 0.0
	ctrl.offset_bottom = 0.0


func _build_ui() -> void:
	_hbox = HBoxContainer.new()
	_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hbox.add_theme_constant_override("separation", 8)
	add_child(_hbox)

	# High-res 2:3 card face
	_card_root = Control.new()
	_card_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_root.custom_minimum_size = Vector2(CARD_W, CARD_H)
	_hbox.add_child(_card_root)

	var shadow: Panel = Panel.new()
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shadow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shadow.add_theme_stylebox_override("panel", UiTheme.make_tooltip_box(Color(0.0, 0.0, 0.0, 0.0)))
	_card_root.add_child(shadow)

	var backing: ColorRect = ColorRect.new()
	backing.color = Color("#0B0E14")
	backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_norm_rect(backing, Rect2(0.065, 0.065, 0.870, 0.870))
	_card_root.add_child(backing)

	_art_holder = Control.new()
	_art_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_holder.clip_contents = true
	_card_root.add_child(_art_holder)

	_art_rect = TextureRect.new()
	_art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_art_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art_holder.add_child(_art_rect)

	_frame_rect = TextureRect.new()
	_frame_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_frame_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_frame_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card_root.add_child(_frame_rect)

	_cost_lbl = _make_lbl(22, Color("#FFF8EB"))
	_cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cost_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cost_lbl.add_theme_constant_override("outline_size", 5)
	_card_root.add_child(_cost_lbl)

	_name_lbl = _make_lbl(15, Color("#F7F1E3"))
	_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_lbl.add_theme_constant_override("outline_size", 3)
	_card_root.add_child(_name_lbl)

	_desc_holder = Control.new()
	_desc_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_root.add_child(_desc_holder)

	var dvb: VBoxContainer = VBoxContainer.new()
	dvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dvb.add_theme_constant_override("separation", 3)
	dvb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_desc_holder.add_child(dvb)

	_stat_lbl = _make_lbl(11, UiTheme.COL_GOLD)
	_stat_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dvb.add_child(_stat_lbl)

	_desc_lbl = _make_lbl(11, UiTheme.COL_TEXT)
	_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dvb.add_child(_desc_lbl)

	_mut_lbl = _make_lbl(10, Color("#FDE68A"))
	_mut_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mut_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dvb.add_child(_mut_lbl)

	# Side panel: 3 Form Branches + Mutations + Keywords
	_side_panel = PanelContainer.new()
	_side_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_side_panel.custom_minimum_size = Vector2(SIDE_W, 0.0)
	_side_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_side_panel.add_theme_stylebox_override("panel", UiTheme.make_tooltip_box(UiTheme.COL_BORDER))
	_hbox.add_child(_side_panel)

	_side_vb = VBoxContainer.new()
	_side_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_side_vb.add_theme_constant_override("separation", 6)
	_side_panel.add_child(_side_vb)


func _make_lbl(sz: int, col: Color) -> Label:
	var l: Label = Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color("#06080C"))
	l.add_theme_constant_override("outline_size", 2)
	return l


func hide_preview() -> void:
	visible = false


func show_for_card(ci: CardInstance, engine: BattleEngine, anchor_rect: Rect2, vp_size: Vector2) -> void:
	if ci == null or engine == null:
		hide_preview()
		return
	var st: BattleState = engine.state
	var cdef: Dictionary = st.gd.get_card(ci.card_id)
	var eff_cost: int = engine.get_effective_card_cost(ci)
	var base_cost: int = int(roundf(float(cdef.get("cost", 0))))
	_render(ci.card_id, cdef, ci.mutations, st.gd, eff_cost, base_cost, st.current_element, anchor_rect, vp_size)


func show_for_card_def(card_id: String, mutations: Array[String], gd: GameData, anchor_rect: Rect2, vp_size: Vector2, active_element: String = "") -> void:
	if gd == null:
		hide_preview()
		return
	var cdef: Dictionary = gd.get_card(card_id)
	if cdef.is_empty():
		hide_preview()
		return
	var base_cost: int = int(roundf(float(cdef.get("cost", 0))))
	_render(card_id, cdef, mutations, gd, base_cost, base_cost, active_element, anchor_rect, vp_size)


func _render(
	card_id: String,
	cdef: Dictionary,
	mutations: Array[String],
	gd: GameData,
	eff_cost: int,
	base_cost: int,
	active_element: String,
	anchor_rect: Rect2,
	vp_size: Vector2
) -> void:
	var ft: String = ArtRegistry.get_frame_type_for_card(cdef)
	var sockets: Dictionary = ArtRegistry.get_frame_sockets(ft)
	_apply_norm_rect(_art_holder, sockets["cavity"] as Rect2)
	_apply_norm_rect(_cost_lbl, sockets["cost"] as Rect2)
	_apply_norm_rect(_name_lbl, sockets["name"] as Rect2)
	_apply_norm_rect(_desc_holder, sockets["desc"] as Rect2)

	_frame_rect.texture = ArtRegistry.get_card_frame_texture(ft)
	_art_rect.texture = ArtRegistry.get_card_texture(card_id)

	var scope: String = str(cdef.get("scope", "universal"))
	var elem: String = str(cdef.get("element", ""))
	var accent: Color = UiTheme.element_color(elem if scope == "element" else scope)

	_cost_lbl.text = str(eff_cost)
	_cost_lbl.add_theme_color_override("font_color", UiTheme.COL_TARGET if eff_cost < base_cost else Color("#FFF8EB"))
	_name_lbl.text = str(cdef.get("name", card_id))

	var rng_txt: String = UiTheme.range_cn(str(cdef.get("range", "global")))
	var tag_txt: String = "%s · %s · %s" % [UiTheme.element_cn(elem if scope == "element" else scope), UiTheme.category_cn(str(cdef.get("category", ""))), rng_txt]
	_stat_lbl.text = tag_txt
	_stat_lbl.add_theme_color_override("font_color", accent)
	_desc_lbl.text = str(cdef.get("desc", ""))

	if not mutations.is_empty():
		var m_parts: Array[String] = []
		for mid: String in mutations:
			m_parts.append("★%s" % str(gd.get_mutation(mid).get("name", mid)))
		_mut_lbl.text = " ".join(m_parts)
		_mut_lbl.visible = true
	else:
		_mut_lbl.visible = false

	# Rebuild side panel
	for ch: Node in _side_vb.get_children():
		ch.queue_free()

	var has_side: bool = false
	if scope == "form":
		has_side = true
		var bhdr: Label = _make_lbl(12, UiTheme.COL_GOLD)
		bhdr.text = "三系形态分支"
		_side_vb.add_child(bhdr)
		var by_e: Dictionary = cdef.get("by_element", {}) as Dictionary
		for el: String in ["kinetic", "thermal", "gravity"]:
			var br: Dictionary = by_e.get(el, {}) as Dictionary
			var is_act: bool = (el == active_element)
			var row_p: PanelContainer = PanelContainer.new()
			row_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row_p.add_theme_stylebox_override("panel", UiTheme.make_box(
				Color(0.18, 0.14, 0.08, 0.92) if is_act else Color(0.10, 0.12, 0.16, 0.85),
				UiTheme.element_color(el) if is_act else Color("#3A3832"),
				2 if is_act else 1, 5, 6, 3
			))
			var rl: Label = _make_lbl(10, UiTheme.element_color(el) if is_act else UiTheme.COL_TEXT)
			rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rl.text = "%s%s：%s" % ["▶ " if is_act else "", UiTheme.element_cn(el), str(br.get("note", ""))]
			row_p.add_child(rl)
			_side_vb.add_child(row_p)

	var kws: Array[Dictionary] = UiTheme.extract_keywords(cdef, mutations, gd)
	var kw_limit: int = mini(4, kws.size())
	if kw_limit > 0:
		has_side = true
		if scope == "form":
			var sep: HSeparator = HSeparator.new()
			_side_vb.add_child(sep)
		for i: int in range(kw_limit):
			var kw: Dictionary = kws[i]
			var kl: Label = _make_lbl(10, UiTheme.COL_TEXT)
			kl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			kl.text = "● %s：%s" % [str(kw["title"]), str(kw["desc"])]
			var kt: Label = _make_lbl(11, kw["color"] as Color)
			kt.text = str(kw["title"])
			var kb: Label = _make_lbl(10, UiTheme.COL_MUTED)
			kb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			kb.text = str(kw["desc"])
			var kvb: VBoxContainer = VBoxContainer.new()
			kvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			kvb.add_theme_constant_override("separation", 1)
			kvb.add_child(kt)
			kvb.add_child(kb)
			_side_vb.add_child(kvb)

	_side_panel.visible = has_side
	visible = true

	var total_w: float = CARD_W + (SIDE_W + 8.0 if has_side else 0.0)
	var total_h: float = CARD_H
	# Keep magnified preview cleanly nestled just above hand dock & away from hero/boss silhouettes
	var px: float = anchor_rect.position.x + (anchor_rect.size.x - total_w) * 0.5
	var py: float = maxf(60.0, anchor_rect.position.y - total_h - 14.0)
	if anchor_rect.position.y > vp_size.y - 290.0:
		# Hovering hand card: nudge away from center battlefield if near middle
		if anchor_rect.get_center().x < vp_size.x * 0.5:
			px = minf(vp_size.x - total_w - 16.0, anchor_rect.end.x + 16.0)
		else:
			px = maxf(16.0, anchor_rect.position.x - total_w - 16.0)
		py = clampf(vp_size.y - total_h - 248.0, 62.0, maxf(62.0, vp_size.y - total_h - 16.0))
	else:
		# Inside grid modal (shop/deck/reward) — place neatly beside anchor
		px = anchor_rect.end.x + 14.0
		if px + total_w > vp_size.x - 14.0:
			px = anchor_rect.position.x - total_w - 14.0
		py = anchor_rect.position.y + (anchor_rect.size.y - total_h) * 0.5
	px = clampf(px, 12.0, maxf(12.0, vp_size.x - total_w - 12.0))
	py = clampf(py, 60.0, maxf(60.0, vp_size.y - total_h - 12.0))
	position = Vector2(px, py)
	size = Vector2(total_w, total_h)
