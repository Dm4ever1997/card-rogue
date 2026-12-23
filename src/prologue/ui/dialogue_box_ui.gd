class_name PrologueDialogueBox
extends Control

signal node_event_triggered(node_data: Dictionary)
signal dialogue_finished(dialogue_id: String, choice_id: String)
signal blip_requested

var chars_per_sec: float = 48.0

var _is_open: bool = false
var _dialogue_id: String = ""
var _nodes: Array[Dictionary] = []
var _node_idx: int = 0
var _choices: Array[Dictionary] = []
var _selected_choice_id: String = ""
var _full_text: String = ""
var _shown_chars: float = 0.0
var _typing_done: bool = false
var _paused_for_modal: bool = false
var _blip_accum: float = 0.0

var _left_portrait: TextureRect = null
var _right_portrait: TextureRect = null
var _box_panel: PanelContainer = null
var _avatar_frame: PanelContainer = null
var _avatar_rect: TextureRect = null
var _speaker_lbl: Label = null
var _text_lbl: Label = null
var _hint_lbl: Label = null
var _choices_box: HBoxContainer = null
var _left_pid: String = ""
var _right_pid: String = ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = PrologueTheme.build_theme()
	visible = false
	_build_ui()


func _build_ui() -> void:
	# Subtle bottom gradient scrim so portraits & text pop crisply
	var scrim: ColorRect = ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.02, 0.035, 0.07, 0.42)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.gui_input.connect(_on_scrim_gui_input)
	add_child(scrim)

	# Left & right 896px transparent half-body portraits
	_left_portrait = TextureRect.new()
	_left_portrait.anchor_left = 0.0
	_left_portrait.anchor_bottom = 1.0
	_left_portrait.anchor_top = 1.0
	_left_portrait.offset_left = 36.0
	_left_portrait.offset_right = 386.0
	_left_portrait.offset_top = -610.0
	_left_portrait.offset_bottom = -165.0
	_left_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_left_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_left_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_left_portrait)

	_right_portrait = TextureRect.new()
	_right_portrait.anchor_left = 1.0
	_right_portrait.anchor_right = 1.0
	_right_portrait.anchor_bottom = 1.0
	_right_portrait.anchor_top = 1.0
	_right_portrait.offset_left = -386.0
	_right_portrait.offset_right = -36.0
	_right_portrait.offset_top = -610.0
	_right_portrait.offset_bottom = -165.0
	_right_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_right_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_right_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_right_portrait)

	# Bottom deep-navy gold-bordered dialogue panel
	_box_panel = PanelContainer.new()
	_box_panel.anchor_left = 0.0
	_box_panel.anchor_right = 1.0
	_box_panel.anchor_top = 1.0
	_box_panel.anchor_bottom = 1.0
	_box_panel.offset_left = 44.0
	_box_panel.offset_right = -44.0
	_box_panel.offset_top = -208.0
	_box_panel.offset_bottom = -20.0
	_box_panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.047, 0.075, 0.125, 0.96), PrologueTheme.COL_GOLD, 2, 10, 18, 14))
	_box_panel.gui_input.connect(_on_scrim_gui_input)
	add_child(_box_panel)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 18)
	_box_panel.add_child(hb)

	# Bottom-left 256x256 avatar box in gold frame
	_avatar_frame = PanelContainer.new()
	_avatar_frame.custom_minimum_size = Vector2(142.0, 142.0)
	_avatar_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_avatar_frame.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.07, 0.11, 0.19, 0.96), PrologueTheme.COL_GOLD, 2, 8, 4, 4))
	hb.add_child(_avatar_frame)

	_avatar_rect = TextureRect.new()
	_avatar_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_avatar_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_avatar_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_avatar_frame.add_child(_avatar_rect)

	# Right side: speaker nameplate + typewriter text + choices + continue prompt
	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	hb.add_child(vb)

	var top_row: HBoxContainer = HBoxContainer.new()
	vb.add_child(top_row)

	_speaker_lbl = Label.new()
	_speaker_lbl.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	_speaker_lbl.add_theme_font_size_override("font_size", 20)
	_speaker_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	top_row.add_child(_speaker_lbl)

	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(sp)

	_hint_lbl = Label.new()
	_hint_lbl.text = "点击 / Space / Enter 继续 ▶"
	_hint_lbl.add_theme_font_size_override("font_size", 13)
	_hint_lbl.add_theme_color_override("font_color", PrologueTheme.COL_MUTED)
	top_row.add_child(_hint_lbl)

	_text_lbl = Label.new()
	_text_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_lbl.add_theme_font_size_override("font_size", 21)
	_text_lbl.add_theme_color_override("font_color", PrologueTheme.COL_TEXT_WARM)
	vb.add_child(_text_lbl)

	_choices_box = HBoxContainer.new()
	_choices_box.alignment = BoxContainer.ALIGNMENT_END
	_choices_box.add_theme_constant_override("separation", 12)
	_choices_box.visible = false
	vb.add_child(_choices_box)


func start_dialogue(dialogue_id: String, nodes_raw: Array, choices_raw: Array = []) -> void:
	_dialogue_id = dialogue_id
	_nodes = []
	for n_var: Variant in nodes_raw:
		if typeof(n_var) == TYPE_DICTIONARY:
			_nodes.append((n_var as Dictionary).duplicate(true))
	_choices = []
	for c_var: Variant in choices_raw:
		if typeof(c_var) == TYPE_DICTIONARY:
			_choices.append((c_var as Dictionary).duplicate(true))
	_selected_choice_id = ""
	_node_idx = 0
	_left_pid = ""
	_right_pid = ""
	_left_portrait.texture = null
	_right_portrait.texture = null
	_paused_for_modal = false
	if _nodes.is_empty():
		_finish()
		return
	_is_open = true
	visible = true
	_show_current_node()


func set_paused_for_modal(paused: bool) -> void:
	_paused_for_modal = paused


func is_dialogue_open() -> bool:
	return _is_open


func advance_or_skip() -> void:
	if not _is_open or _paused_for_modal:
		return
	if not _typing_done:
		_shown_chars = float(_full_text.length())
		_typing_done = true
		_text_lbl.text = _full_text
		_refresh_choices_visibility()
		return
	if _node_idx == _nodes.size() - 1 and not _choices.is_empty():
		return
	_node_idx += 1
	if _node_idx >= _nodes.size():
		_finish()
	else:
		_show_current_node()


func _show_current_node() -> void:
	var nd: Dictionary = _nodes[_node_idx]
	var ps: PrologueStateManager = get_node_or_null("/root/PrologueState") as PrologueStateManager
	var raw_speaker: String = str(nd.get("speaker", "系统"))
	var speaker: String = ps.format_text(raw_speaker) if ps != null else raw_speaker
	var pid: String = str(nd.get("portrait_id", ""))
	if pid == "":
		pid = _infer_portrait_id(raw_speaker)
	var raw_txt: String = str(nd.get("text", ""))
	_full_text = ps.format_text(raw_txt) if ps != null else raw_txt

	var is_system: bool = (pid == "" or raw_speaker == "系统" or raw_speaker == "逆熵核心")
	_speaker_lbl.text = speaker
	_speaker_lbl.add_theme_color_override("font_color", PrologueTheme.COL_CYAN if is_system else PrologueTheme.COL_GOLD_BRIGHT)
	_box_panel.add_theme_stylebox_override(
		"panel",
		PrologueTheme.make_panel(
			Color(0.04, 0.08, 0.14, 0.96) if is_system else Color(0.047, 0.075, 0.125, 0.96),
			PrologueTheme.COL_CYAN if is_system else PrologueTheme.COL_GOLD,
			2, 10, 18, 14
		)
	)

	# Portrait + Avatar display (417 on left, everyone else on right)
	# When a large half-body portrait is shown, hide the duplicate bottom-left square avatar (only show avatar for radio / portrait-less speakers!)
	if pid != "":
		var ptex: Texture2D = PrologueTheme.load_portrait(pid)
		var atex: Texture2D = PrologueTheme.load_avatar(pid)
		_avatar_frame.visible = (ptex == null and atex != null)
		_avatar_rect.texture = atex
		if pid == "417":
			_left_pid = pid
			_left_portrait.texture = ptex
			_left_portrait.modulate = Color(1.0, 1.0, 1.0, 1.0)
			_right_portrait.modulate = Color(0.58, 0.62, 0.72, 0.85)
		else:
			_right_pid = pid
			_right_portrait.texture = ptex
			_right_portrait.modulate = Color(1.0, 1.0, 1.0, 1.0)
			_left_portrait.modulate = Color(0.58, 0.62, 0.72, 0.85)
	else:
		_avatar_frame.visible = false
		_left_portrait.modulate = Color(0.55, 0.60, 0.70, 0.70)
		_right_portrait.modulate = Color(0.55, 0.60, 0.70, 0.70)

	_left_portrait.visible = (_left_portrait.texture != null)
	_right_portrait.visible = (_right_portrait.texture != null)

	_shown_chars = 0.0
	_typing_done = (DisplayServer.get_name() == "headless" or chars_per_sec >= 999.0)
	_text_lbl.text = _full_text if _typing_done else ""
	_refresh_choices_visibility()
	node_event_triggered.emit(nd)


func _infer_portrait_id(speaker: String) -> String:
	if speaker.begins_with("417"):
		return "417"
	if speaker.begins_with("418"):
		return "418"
	if speaker.begins_with("凡恩"):
		return "fann"
	if speaker.begins_with("门房老李") or speaker == "老李":
		return "old_li"
	if speaker == "老陈":
		return "chen"
	if speaker == "托马":
		return "toma"
	if speaker == "伊内斯":
		return "ines"
	if speaker == "苗岚":
		return "miao"
	if speaker == "7" or speaker == "7 号":
		return "seven"
	if speaker == "老板" or speaker == "情报商":
		return "merchant"
	if speaker == "孩子":
		return "child"
	if speaker == "维修工" or speaker == "船工":
		return "worker"
	return ""


func _refresh_choices_visibility() -> void:
	for ch: Node in _choices_box.get_children():
		ch.queue_free()
	var show_choices: bool = (_typing_done and _node_idx == _nodes.size() - 1 and not _choices.is_empty())
	_choices_box.visible = show_choices
	_hint_lbl.visible = not show_choices
	if show_choices:
		for c: Dictionary in _choices:
			var cid: String = str(c.get("id", ""))
			var btn: Button = Button.new()
			btn.text = str(c.get("label", cid))
			PrologueTheme.style_primary_button(btn)
			btn.pressed.connect(func() -> void:
				_selected_choice_id = cid
				_finish()
			)
			_choices_box.add_child(btn)


func _finish() -> void:
	var did: String = _dialogue_id
	var cid: String = _selected_choice_id
	_is_open = false
	visible = false
	dialogue_finished.emit(did, cid)


func _process(delta: float) -> void:
	if not _is_open or _paused_for_modal or _typing_done:
		return
	_shown_chars += chars_per_sec * delta
	_blip_accum += delta
	if _blip_accum >= 0.08:
		_blip_accum = 0.0
		blip_requested.emit()
	var count: int = mini(_full_text.length(), int(floor(_shown_chars)))
	_text_lbl.text = _full_text.left(count)
	if count >= _full_text.length():
		_typing_done = true
		_refresh_choices_visibility()


func _on_scrim_gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb: InputEventMouseButton = ev as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			advance_or_skip()


func _unhandled_input(ev: InputEvent) -> void:
	if not _is_open or _paused_for_modal:
		return
	if ev is InputEventKey:
		var ke: InputEventKey = ev as InputEventKey
		if ke.pressed and not ke.echo and (ke.keycode == KEY_SPACE or ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER or ke.keycode == KEY_E):
			get_viewport().set_input_as_handled()
			advance_or_skip()
