class_name PrologueWiringPuzzle
extends Control

signal puzzle_solved(result: Dictionary)
signal closed
signal wire_snapped

const WIRE_COLORS: Dictionary = {
	"red": Color("#E06C75"),
	"yellow": Color("#F0C975"),
	"blue": Color("#38BDF8"),
}
const WIRE_LABELS: Dictionary = {
	"red": "红线",
	"yellow": "黄线",
	"blue": "蓝线",
}
const PORT_LABELS: Dictionary = {
	"lighting": "照明回路",
	"power": "动力回路",
	"access": "门禁回路",
}

var _state: PrologueStateManager = null
var _selected_wire: String = ""
var _connections: Dictionary = {} # port_id -> wire_id
var _error_count: int = 0

var _wire_btns: Dictionary[String, Button] = {}
var _port_btns: Dictionary[String, Button] = {}
var _cable_canvas: Control = null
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
	panel.custom_minimum_size = Vector2(720.0, 440.0)
	panel.add_theme_stylebox_override("panel", PrologueTheme.make_panel(Color(0.047, 0.075, 0.125, 0.98), PrologueTheme.COL_GOLD, 2, 10, 24, 20))
	center.add_child(panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)

	var hdr: HBoxContainer = HBoxContainer.new()
	vb.add_child(hdr)

	var title: Label = Label.new()
	title.text = "后仓配电箱 · 回路接线"
	title.add_theme_font_override("font", UiTheme.get_ui_font_bold())
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	hdr.add_child(title)

	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(sp)

	var close_btn: Button = Button.new()
	close_btn.text = "返回 [Esc]"
	close_btn.pressed.connect(_close)
	hdr.add_child(close_btn)

	var hint: Label = Label.new()
	hint.text = "先点击左侧接线端（红 / 黄 / 蓝），再点击右侧目标端（照明 / 动力 / 门禁）完成连接。"
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", PrologueTheme.COL_MUTED)
	vb.add_child(hint)

	# Interactive wiring board with live curved cable canvas
	var board: Control = Control.new()
	board.custom_minimum_size = Vector2(660.0, 220.0)
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(board)

	var left_vb: VBoxContainer = VBoxContainer.new()
	left_vb.position = Vector2(12.0, 14.0)
	left_vb.size = Vector2(160.0, 196.0)
	left_vb.add_theme_constant_override("separation", 20)
	board.add_child(left_vb)

	for wid: String in ["red", "yellow", "blue"]:
		var wb: Button = Button.new()
		wb.text = str(WIRE_LABELS[wid])
		wb.custom_minimum_size = Vector2(150.0, 48.0)
		var wc: Color = WIRE_COLORS[wid] as Color
		var sb: StyleBoxFlat = PrologueTheme.make_button(Color(wc.r * 0.24, wc.g * 0.24, wc.b * 0.24, 0.96), wc, 6, 12, 8)
		wb.add_theme_stylebox_override("normal", sb)
		wb.pressed.connect(func() -> void: select_wire(wid))
		left_vb.add_child(wb)
		_wire_btns[wid] = wb

	var right_vb: VBoxContainer = VBoxContainer.new()
	right_vb.position = Vector2(476.0, 14.0)
	right_vb.size = Vector2(172.0, 196.0)
	right_vb.add_theme_constant_override("separation", 20)
	board.add_child(right_vb)

	for pid: String in ["lighting", "power", "access"]:
		var pb: Button = Button.new()
		pb.text = str(PORT_LABELS[pid])
		pb.custom_minimum_size = Vector2(168.0, 48.0)
		pb.pressed.connect(func() -> void: connect_selected_to_port(pid))
		right_vb.add_child(pb)
		_port_btns[pid] = pb

	_cable_canvas = Control.new()
	_cable_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cable_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cable_canvas.draw.connect(_draw_cables)
	board.add_child(_cable_canvas)

	_status_lbl = Label.new()
	_status_lbl.text = "7 号提示：红的是灯，别接反。"
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_CYAN)
	vb.add_child(_status_lbl)

	var foot: HBoxContainer = HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override("separation", 12)
	vb.add_child(foot)

	var reset_btn: Button = Button.new()
	reset_btn.text = "清空重连"
	reset_btn.pressed.connect(reset_connections)
	foot.add_child(reset_btn)

	var confirm_btn: Button = Button.new()
	confirm_btn.text = "合闸验证"
	confirm_btn.custom_minimum_size = Vector2(140.0, 40.0)
	PrologueTheme.style_primary_button(confirm_btn)
	confirm_btn.pressed.connect(verify_connections)
	foot.add_child(confirm_btn)


func open_puzzle(p_state: PrologueStateManager) -> void:
	_state = p_state
	_error_count = 0
	_selected_wire = "red"
	if _state != null and _state.is_flag_true("p4_lift_powered"):
		_connections = { "lighting": "red", "power": "yellow", "access": "blue" }
		_status_lbl.text = "服务电梯已恢复供电。"
		_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GREEN)
	else:
		_connections = {}
		_status_lbl.text = "7 号提示：红的是灯，别接反。"
		_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_CYAN)
	_refresh_visuals()
	visible = true


func select_wire(wire_id: String) -> void:
	if WIRE_COLORS.has(wire_id):
		_selected_wire = wire_id
		_refresh_visuals()


func connect_selected_to_port(port_id: String) -> void:
	if _selected_wire == "" or not PORT_LABELS.has(port_id):
		return
	connect_wire(port_id, _selected_wire)


func connect_wire(port_id: String, wire_id: String) -> void:
	if not PORT_LABELS.has(port_id) or not WIRE_COLORS.has(wire_id):
		return
	# Ensure one-to-one mapping: disconnect wire from any previous port
	for existing_port: String in _connections.keys():
		if str(_connections[existing_port]) == wire_id:
			_connections.erase(existing_port)
	_connections[port_id] = wire_id
	wire_snapped.emit()
	_refresh_visuals()


func reset_connections() -> void:
	_connections.clear()
	_status_lbl.text = "已清空连接，请重新接线。"
	_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_MUTED)
	_refresh_visuals()


func verify_connections() -> Dictionary:
	if _state == null:
		return { "ok": false, "reason": "no_state" }
	var res: Dictionary = _state.solve_p4_wiring(_connections)
	if bool(res.get("ok", false)):
		_status_lbl.text = "合闸成功！服务电梯恢复供电（+20 光铸点）。"
		_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GREEN)
		visible = false
		puzzle_solved.emit(res)
	else:
		_error_count += 1
		_connections.clear()
		if _error_count >= 3:
			_status_lbl.text = "回路短路复位！明确标注：红线→照明，黄线→动力，蓝线→门禁。"
		else:
			_status_lbl.text = "火花闪过，回路复位！提示：红线接照明回路，黄线接动力。"
		_status_lbl.add_theme_color_override("font_color", PrologueTheme.COL_RED)
		_refresh_visuals()
	return res


func _refresh_visuals() -> void:
	for wid: String in _wire_btns.keys():
		var wc: Color = WIRE_COLORS[wid] as Color
		var sel: bool = (wid == _selected_wire)
		var sb: StyleBoxFlat = PrologueTheme.make_button(
			Color(wc.r * (0.42 if sel else 0.22), wc.g * (0.42 if sel else 0.22), wc.b * (0.42 if sel else 0.22), 0.96),
			Color("#FFF8E8") if sel else wc,
			6, 12, 8
		)
		sb.set_border_width_all(2 if sel else 1)
		_wire_btns[wid].add_theme_stylebox_override("normal", sb)
		_wire_btns[wid].text = "%s%s" % [str(WIRE_LABELS[wid]), " ◀" if sel else ""]

	for pid: String in _port_btns.keys():
		var bound_w: String = str(_connections.get(pid, ""))
		var b_lbl: String = str(PORT_LABELS[pid])
		if bound_w != "":
			_port_btns[pid].text = "%s [%s]" % [b_lbl, str(WIRE_LABELS[bound_w])]
			var wc2: Color = WIRE_COLORS[bound_w] as Color
			_port_btns[pid].add_theme_stylebox_override("normal", PrologueTheme.make_button(Color("#1A2B45"), wc2, 6, 10, 8))
		else:
			_port_btns[pid].text = b_lbl
			_port_btns[pid].add_theme_stylebox_override("normal", PrologueTheme.make_button(PrologueTheme.COL_NAVY_CARD, PrologueTheme.COL_GOLD_DIM, 6, 10, 8))

	if _cable_canvas != null:
		_cable_canvas.queue_redraw()


func _draw_cables() -> void:
	if _cable_canvas == null:
		return
	for pid_var: Variant in _connections.keys():
		var pid: String = str(pid_var)
		var wid: String = str(_connections[pid_var])
		if not _wire_btns.has(wid) or not _port_btns.has(pid):
			continue
		var wb: Button = _wire_btns[wid]
		var pb: Button = _port_btns[pid]
		var wb_parent: Control = wb.get_parent() as Control
		var pb_parent: Control = pb.get_parent() as Control
		if wb_parent == null or pb_parent == null:
			continue
		var p0: Vector2 = wb_parent.position + wb.position + Vector2(wb.size.x, wb.size.y * 0.5)
		var p3: Vector2 = pb_parent.position + pb.position + Vector2(0.0, pb.size.y * 0.5)
		var c1: Vector2 = p0 + Vector2(115.0, 0.0)
		var c2: Vector2 = p3 - Vector2(115.0, 0.0)
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(25):
			var t: float = float(i) / 24.0
			var omt: float = 1.0 - t
			var pt: Vector2 = p0 * (omt * omt * omt) + c1 * (3.0 * omt * omt * t) + c2 * (3.0 * omt * t * t) + p3 * (t * t * t)
			pts.append(pt)
		var col: Color = WIRE_COLORS.get(wid, PrologueTheme.COL_GOLD) as Color
		_cable_canvas.draw_polyline(pts, Color(col.r, col.g, col.b, 0.35), 9.0, true)
		_cable_canvas.draw_polyline(pts, col, 4.2, true)
		_cable_canvas.draw_circle(p0, 5.5, col)
		_cable_canvas.draw_circle(p3, 5.5, col)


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
