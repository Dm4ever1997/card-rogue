class_name PrologueHud
extends Control

signal clue_board_requested
signal pause_menu_requested
signal world_map_requested

var minimap: PrologueMinimapWidget = null

var _tl_panel: PanelContainer = null
var _tr_panel: PanelContainer = null
var _area_lbl: Label = null
var _obj_lbl: Label = null
var _shards_lbl: Label = null
var _clue_lbl: Label = null
var _oxy_lbl: Label = null
var _fuel_lbl: Label = null
var _bio_lbl: Label = null
var _supplies_box: HBoxContainer = null

var _interact_pill: PanelContainer = null
var _interact_lbl: Label = null
var _bottom_right_bar: HBoxContainer = null
var _toast_pill: PanelContainer = null
var _toast_lbl: Label = null
var _toast_timer: float = 0.0
var _save_pill: PanelContainer = null
var _save_timer: float = 0.0

var _comm_panel: PanelContainer = null
var _comm_avatar: TextureRect = null
var _comm_name: Label = null
var _comm_text: Label = null
var _comm_timer: float = 0.0

var _arrow_layer: Control = null
var _target_screen_dir: Vector2 = Vector2.ZERO
var _show_arrow: bool = false
var arrow_enabled: bool = true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = PrologueTheme.build_theme()
	_build_hud()


func _build_hud() -> void:
	# Top-left: Area name + current objective tracker
	var tl_panel: PanelContainer = PanelContainer.new()
	_tl_panel = tl_panel
	tl_panel.anchor_left = 0.0
	tl_panel.anchor_top = 0.0
	tl_panel.offset_left = 18.0
	tl_panel.offset_top = 16.0
	tl_panel.offset_right = 382.0
	tl_panel.offset_bottom = 96.0
	tl_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl_panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.047, 0.075, 0.125, 0.90), PrologueTheme.COL_GOLD, 1, 8, 14, 10))
	add_child(tl_panel)

	var tl_vb: VBoxContainer = VBoxContainer.new()
	tl_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl_vb.add_theme_constant_override("separation", 4)
	tl_panel.add_child(tl_vb)

	_area_lbl = Label.new()
	_area_lbl.text = "第九层 · 管廊"
	_area_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_area_lbl.add_theme_font_size_override("font_size", 18)
	_area_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	tl_vb.add_child(_area_lbl)

	_obj_lbl = Label.new()
	_obj_lbl.text = "目标：修补管廊漏点（0/3）"
	_obj_lbl.add_theme_font_size_override("font_size", 14)
	_obj_lbl.add_theme_color_override("font_color", PrologueTheme.COL_TEXT)
	_obj_lbl.clip_text = true
	tl_vb.add_child(_obj_lbl)

	# 418 Communication Bubble (below top-left objective box, completely clear of top-right minimap!)
	_comm_panel = PanelContainer.new()
	_comm_panel.anchor_left = 0.0
	_comm_panel.anchor_top = 0.0
	_comm_panel.offset_left = 18.0
	_comm_panel.offset_right = 382.0
	_comm_panel.offset_top = 104.0
	_comm_panel.offset_bottom = 188.0
	_comm_panel.visible = false
	_comm_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_comm_panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.055, 0.09, 0.16, 0.94), PrologueTheme.COL_CYAN, 1, 8, 10, 8))
	add_child(_comm_panel)

	var comm_hb: HBoxContainer = HBoxContainer.new()
	comm_hb.add_theme_constant_override("separation", 10)
	_comm_panel.add_child(comm_hb)

	_comm_avatar = TextureRect.new()
	_comm_avatar.custom_minimum_size = Vector2(56.0, 56.0)
	_comm_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_comm_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_comm_avatar.texture = PrologueTheme.load_avatar("418")
	comm_hb.add_child(_comm_avatar)

	var comm_vb: VBoxContainer = VBoxContainer.new()
	comm_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	comm_hb.add_child(comm_vb)

	_comm_name = Label.new()
	_comm_name.text = "418 · 通讯"
	_comm_name.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_comm_name.add_theme_font_size_override("font_size", 13)
	_comm_name.add_theme_color_override("font_color", PrologueTheme.COL_CYAN)
	comm_vb.add_child(_comm_name)

	_comm_text = Label.new()
	_comm_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_comm_text.add_theme_font_size_override("font_size", 13)
	_comm_text.add_theme_color_override("font_color", PrologueTheme.COL_TEXT)
	comm_vb.add_child(_comm_text)

	# Top-right: Resource bar using the 4 P1 icons (light_shard, oxygen_tank, fuel_rod, bio_sample) + Clues
	var tr_panel: PanelContainer = PanelContainer.new()
	_tr_panel = tr_panel
	tr_panel.anchor_left = 1.0
	tr_panel.anchor_right = 1.0
	tr_panel.anchor_top = 0.0
	tr_panel.offset_left = -450.0
	tr_panel.offset_right = -18.0
	tr_panel.offset_top = 16.0
	tr_panel.offset_bottom = 66.0
	tr_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr_panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.047, 0.075, 0.125, 0.90), PrologueTheme.COL_GOLD, 1, 8, 14, 8))
	add_child(tr_panel)

	var tr_hb: HBoxContainer = HBoxContainer.new()
	tr_hb.alignment = BoxContainer.ALIGNMENT_END
	tr_hb.add_theme_constant_override("separation", 14)
	tr_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr_panel.add_child(tr_hb)

	_shards_lbl = _make_icon_counter(tr_hb, "light_shard", "0", PrologueTheme.COL_GOLD_BRIGHT)
	_supplies_box = HBoxContainer.new()
	_supplies_box.add_theme_constant_override("separation", 10)
	_supplies_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr_hb.add_child(_supplies_box)
	_oxy_lbl = _make_icon_counter(_supplies_box, "oxygen_tank", "0/2", PrologueTheme.COL_CYAN)
	_fuel_lbl = _make_icon_counter(_supplies_box, "fuel_rod", "0/4", PrologueTheme.COL_AMBER)
	_bio_lbl = _make_icon_counter(_supplies_box, "bio_sample", "0/1", PrologueTheme.COL_GREEN)

	_clue_lbl = Label.new()
	_clue_lbl.text = "线索 0/12"
	_clue_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_clue_lbl.add_theme_font_size_override("font_size", 14)
	_clue_lbl.add_theme_color_override("font_color", PrologueTheme.COL_CYAN)
	tr_hb.add_child(_clue_lbl)

	# Top-right below resource bar: Live Real-Time Minimap Widget
	minimap = PrologueMinimapWidget.new()
	minimap.name = "MinimapWidget"
	minimap.anchor_left = 1.0
	minimap.anchor_right = 1.0
	minimap.anchor_top = 0.0
	minimap.anchor_bottom = 0.0
	minimap.world_map_requested.connect(func() -> void: world_map_requested.emit())
	add_child(minimap)

	# Bottom-center: Contextual [E] interact prompt
	_interact_pill = PanelContainer.new()
	_interact_pill.anchor_left = 0.5
	_interact_pill.anchor_right = 0.5
	_interact_pill.anchor_top = 1.0
	_interact_pill.anchor_bottom = 1.0
	_interact_pill.offset_left = -220.0
	_interact_pill.offset_right = 220.0
	_interact_pill.offset_top = -62.0
	_interact_pill.offset_bottom = -20.0
	_interact_pill.visible = false
	_interact_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interact_pill.add_theme_stylebox_override("panel", PrologueTheme.make_pill(Color(0.055, 0.088, 0.15, 0.94), PrologueTheme.COL_GOLD_BRIGHT, 16, 8))
	add_child(_interact_pill)

	_interact_lbl = Label.new()
	_interact_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_interact_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_interact_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_interact_lbl.add_theme_font_size_override("font_size", 15)
	_interact_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	_interact_pill.add_child(_interact_lbl)

	# Bottom-right: Quick buttons [M] Map, [Tab] Clue Board, [Esc] Menu
	_bottom_right_bar = HBoxContainer.new()
	_bottom_right_bar.anchor_left = 1.0
	_bottom_right_bar.anchor_right = 1.0
	_bottom_right_bar.anchor_top = 1.0
	_bottom_right_bar.anchor_bottom = 1.0
	_bottom_right_bar.offset_left = -384.0
	_bottom_right_bar.offset_right = -18.0
	_bottom_right_bar.offset_top = -58.0
	_bottom_right_bar.offset_bottom = -18.0
	_bottom_right_bar.alignment = BoxContainer.ALIGNMENT_END
	_bottom_right_bar.add_theme_constant_override("separation", 10)
	add_child(_bottom_right_bar)

	var map_btn: Button = Button.new()
	map_btn.text = "[M] 地图"
	map_btn.focus_mode = Control.FOCUS_NONE
	map_btn.pressed.connect(func() -> void: world_map_requested.emit())
	_bottom_right_bar.add_child(map_btn)

	var clue_btn: Button = Button.new()
	clue_btn.text = "[Tab] 线索板"
	clue_btn.focus_mode = Control.FOCUS_NONE
	clue_btn.pressed.connect(func() -> void: clue_board_requested.emit())
	_bottom_right_bar.add_child(clue_btn)

	var esc_btn: Button = Button.new()
	esc_btn.text = "[Esc] 菜单"
	esc_btn.focus_mode = Control.FOCUS_NONE
	esc_btn.pressed.connect(func() -> void: pause_menu_requested.emit())
	_bottom_right_bar.add_child(esc_btn)

	# Non-blocking Toast notification (bottom-left)
	_toast_pill = PanelContainer.new()
	_toast_pill.anchor_left = 0.0
	_toast_pill.anchor_top = 1.0
	_toast_pill.anchor_bottom = 1.0
	_toast_pill.offset_left = 18.0
	_toast_pill.offset_right = 440.0
	_toast_pill.offset_top = -112.0
	_toast_pill.offset_bottom = -66.0
	_toast_pill.visible = false
	_toast_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_pill.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.05, 0.09, 0.16, 0.94), PrologueTheme.COL_CYAN, 1, 8, 12, 8))
	add_child(_toast_pill)

	_toast_lbl = Label.new()
	_toast_lbl.add_theme_font_size_override("font_size", 14)
	_toast_lbl.add_theme_color_override("font_color", PrologueTheme.COL_TEXT_WARM)
	_toast_lbl.clip_text = true
	_toast_pill.add_child(_toast_lbl)

	# Autosave indicator badge (bottom-left below toast)
	_save_pill = PanelContainer.new()
	_save_pill.anchor_left = 0.0
	_save_pill.anchor_top = 1.0
	_save_pill.anchor_bottom = 1.0
	_save_pill.offset_left = 18.0
	_save_pill.offset_right = 152.0
	_save_pill.offset_top = -54.0
	_save_pill.offset_bottom = -20.0
	_save_pill.visible = false
	_save_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_save_pill.add_theme_stylebox_override("panel", PrologueTheme.make_pill(Color(0.04, 0.08, 0.14, 0.88), PrologueTheme.COL_GREEN, 12, 5))
	add_child(_save_pill)

	var save_lbl: Label = Label.new()
	save_lbl.text = "● 已自动记录"
	save_lbl.add_theme_font_size_override("font_size", 12)
	save_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GREEN)
	_save_pill.add_child(save_lbl)

	# Directional objective arrow overlay
	_arrow_layer = Control.new()
	_arrow_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arrow_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow_layer.draw.connect(_draw_objective_arrow)
	add_child(_arrow_layer)


func _make_icon_counter(parent: HBoxContainer, icon_name: String, init_text: String, col: Color) -> Label:
	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(hb)

	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(24.0, 24.0)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture = PrologueTheme.load_icon(icon_name)
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(icon_rect)

	var lbl: Label = Label.new()
	lbl.text = init_text
	lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", col)
	hb.add_child(lbl)
	return lbl


func sync_state(p_state: PrologueStateManager, area_name: String, objective_text: String) -> void:
	if _area_lbl != null:
		_area_lbl.text = area_name
	if _obj_lbl != null:
		_obj_lbl.text = objective_text
	if p_state == null:
		return
	if _shards_lbl != null:
		_shards_lbl.text = str(p_state.shards)
	if _oxy_lbl != null:
		_oxy_lbl.text = "%d/2" % int(p_state.supplies.get("oxygen", 0))
	if _fuel_lbl != null:
		_fuel_lbl.text = "%d/4" % int(p_state.supplies.get("fuel", 0))
	if _bio_lbl != null:
		_bio_lbl.text = "%d/1" % int(p_state.supplies.get("biomaterial", 0))
	if _clue_lbl != null:
		var prog: Dictionary = p_state.get_clue_progress()
		_clue_lbl.text = "线索 %d/%d" % [int(prog.get("total_found", 0)), int(prog.get("total", 12))]


func sync_minimap_snapshot(snapshot: Dictionary, short_title: String) -> void:
	if minimap != null:
		minimap.set_area_snapshot(snapshot, short_title)


func update_minimap_player(world_pos: Vector2, facing: String) -> void:
	if minimap != null:
		minimap.update_player(world_pos, facing)


func set_explore_controls_visible(vis: bool) -> void:
	if _bottom_right_bar != null:
		_bottom_right_bar.visible = vis
	if minimap != null:
		minimap.visible = vis
	if not vis and _interact_pill != null:
		_interact_pill.visible = false


func set_dialogue_focus(active: bool) -> void:
	var target_a: float = 0.45 if active else 1.0
	if _tl_panel != null:
		_tl_panel.modulate.a = target_a
	if _tr_panel != null:
		_tr_panel.modulate.a = target_a


func set_interact_prompt(prompt_text: String) -> void:
	if _interact_pill == null or _interact_lbl == null:
		return
	if prompt_text == "":
		_interact_pill.visible = false
	else:
		_interact_lbl.text = "[E] %s" % prompt_text
		_interact_pill.visible = true


func show_toast(msg: String, duration: float = 3.2) -> void:
	if _toast_pill == null or _toast_lbl == null:
		return
	_toast_lbl.text = msg
	_toast_pill.visible = true
	_toast_timer = duration


func show_autosave_badge() -> void:
	if _save_pill == null:
		return
	_save_pill.visible = true
	_save_timer = 2.0


func show_comm_bubble(speaker: String, text: String, avatar_id: String = "418", duration: float = 4.2) -> void:
	if _comm_panel == null:
		return
	_comm_name.text = "%s · 通讯" % speaker
	_comm_text.text = text
	_comm_avatar.texture = PrologueTheme.load_avatar(avatar_id)
	_comm_panel.visible = true
	_comm_timer = duration


func set_objective_direction(dir_vec: Vector2, should_show: bool) -> void:
	_target_screen_dir = dir_vec
	_show_arrow = should_show and arrow_enabled
	if _arrow_layer != null:
		_arrow_layer.queue_redraw()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_pill != null:
			_toast_pill.visible = false
	if _save_timer > 0.0:
		_save_timer -= delta
		if _save_timer <= 0.0 and _save_pill != null:
			_save_pill.visible = false
	if _comm_timer > 0.0:
		_comm_timer -= delta
		if _comm_timer <= 0.0 and _comm_panel != null:
			_comm_panel.visible = false


func _draw_objective_arrow() -> void:
	if not _show_arrow or _arrow_layer == null or _target_screen_dir.length_squared() < 0.01:
		return
	var sz: Vector2 = _arrow_layer.size
	var center: Vector2 = sz * 0.5
	var dir: Vector2 = _target_screen_dir.normalized()
	# Push cleanly to outer safe margin (>= 45px clear of P4 rightmost stall NPC & clear of top-right minimap)
	var pos: Vector2 = center + Vector2(dir.x * (sz.x * 0.474), dir.y * (sz.y * 0.34))
	pos.x = clampf(pos.x, 30.0, sz.x - 22.0)
	pos.y = clampf(pos.y, 118.0, sz.y - 140.0)
	if pos.x > sz.x - 244.0 and pos.y < 238.0:
		pos.y = 242.0
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var tri: PackedVector2Array = PackedVector2Array([
		pos + dir * 10.0,
		pos - dir * 6.0 + perp * 6.0,
		pos - dir * 6.0 - perp * 6.0,
	])
	_arrow_layer.draw_colored_polygon(tri, Color(0.94, 0.79, 0.46, 0.88))
	_arrow_layer.draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color("#FFF9E8"), 1.2, true)
