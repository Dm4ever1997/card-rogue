class_name FannedHand
extends Control

signal card_clicked(instance_id: int)
signal card_drag_started(instance_id: int, global_pos: Vector2)
signal card_hovered(instance_id: int, entering: bool)
signal card_hovered_view(card_view: CardView, entering: bool)

const CARD_W: float = 154.0
const CARD_H: float = 231.0

var _card_views: Array[CardView] = []
var _base_pos: Dictionary[int, Vector2] = {}
var _base_rot: Dictionary[int, float] = {}
var _known_ids: Dictionary[int, bool] = {}
var _hovered_id: int = -1
var _selected_id: int = -1
var _tweens: Dictionary[int, Tween] = {}
var _wave_t: float = 0.0
var _deal_origin_global: Vector2 = Vector2(96.0, 620.0)


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(0.0, 232.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_deal_origin(global_pt: Vector2) -> void:
	_deal_origin_global = global_pt


func play_opening_deal(sfx: SfxSynth) -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	var empty_known: Dictionary[int, bool] = {}
	_layout_cards(true, empty_known)
	if sfx == null:
		return
	for i: int in range(_card_views.size()):
		var delay: float = minf(0.36, float(i) * 0.062)
		var step_i: int = i
		var tmr: SceneTreeTimer = get_tree().create_timer(delay, true, false, true)
		tmr.timeout.connect(func() -> void:
			if is_instance_valid(sfx):
				sfx.play_combo("card_draw", step_i, -10.5)
		)


func get_card_views() -> Array[CardView]:
	return _card_views


func get_card_center_global(instance_id: int) -> Vector2:
	if _base_pos.has(instance_id):
		var bp: Vector2 = _base_pos[instance_id]
		return global_position + bp + Vector2(CARD_W * 0.5, CARD_H * 0.25)
	for cv: CardView in _card_views:
		if cv.instance_id == instance_id:
			return global_position + cv.position + Vector2(cv.size.x * 0.5, cv.size.y * 0.25)
	return global_position + size * 0.5


func get_card_top_center_global(instance_id: int) -> Vector2:
	if _base_pos.has(instance_id):
		var bp: Vector2 = _base_pos[instance_id]
		return global_position + bp + Vector2(CARD_W * 0.5, 4.0)
	for cv: CardView in _card_views:
		if cv.instance_id == instance_id:
			return global_position + cv.position + Vector2(CARD_W * 0.5, 4.0)
	return global_position + Vector2(size.x * 0.5, 4.0)


func sync_hand(
	engine: BattleEngine,
	ui_mode: String,
	selected_id: int,
	pending_discards: Array[int],
	animate: bool = true
) -> void:
	_selected_id = selected_id
	var prev_known: Dictionary[int, bool] = _known_ids.duplicate()
	var prev_pos: Dictionary[int, Vector2] = {}
	var prev_rot: Dictionary[int, float] = {}
	for old_cv: CardView in _card_views:
		if is_instance_valid(old_cv):
			prev_pos[old_cv.instance_id] = old_cv.position
			prev_rot[old_cv.instance_id] = old_cv.rotation_degrees
	_known_ids.clear()
	for child: Node in get_children():
		child.queue_free()
	_card_views.clear()
	_tweens.clear()
	_base_pos.clear()
	_base_rot.clear()

	for ci: CardInstance in engine.state.hand:
		_known_ids[ci.instance_id] = true
		var cv: CardView = CardView.new()
		cv.card_clicked.connect(func(cid: int) -> void: card_clicked.emit(cid))
		cv.card_drag_started.connect(func(cid: int, gpos: Vector2) -> void: card_drag_started.emit(cid, gpos))
		cv.card_hovered.connect(_on_card_hovered.bind(cv))
		add_child(cv)
		if prev_pos.has(ci.instance_id):
			cv.position = prev_pos[ci.instance_id]
			cv.rotation_degrees = prev_rot[ci.instance_id]
		cv.render_card(
			ci,
			engine,
			ui_mode,
			ui_mode == "targeting" and ci.instance_id == selected_id,
			pending_discards.has(ci.instance_id)
		)
		_card_views.append(cv)

	_layout_cards(animate, prev_known)


func _on_card_hovered(instance_id: int, entering: bool, cv: CardView) -> void:
	if entering:
		_hovered_id = instance_id
	elif _hovered_id == instance_id:
		_hovered_id = -1
	card_hovered.emit(instance_id, entering)
	card_hovered_view.emit(cv, entering)
	_layout_cards(true, _known_ids)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and not _card_views.is_empty():
		_layout_cards(false, _known_ids)


func _layout_cards(animate: bool, prev_known: Dictionary[int, bool]) -> void:
	var n: int = _card_views.size()
	if n == 0:
		return
	var w: float = maxf(size.x, CARD_W + 20.0)
	var h: float = maxf(size.y, CARD_H + 12.0)
	var avail_w: float = maxf(10.0, w - CARD_W - 12.0)
	var ideal_step: float = CARD_W + 10.0
	var step: float = minf(ideal_step, avail_w / float(n - 1)) if n > 1 else 0.0
	var span_w: float = step * float(n - 1) + CARD_W
	var start_x: float = (w - span_w) * 0.5
	var center_idx: float = float(n - 1) * 0.5

	var active_idx: int = -1
	for i: int in range(n):
		if _card_views[i].instance_id == _hovered_id or _card_views[i].instance_id == _selected_id:
			active_idx = i
			break

	var deal_idx: int = 0
	for i: int in range(n):
		var cv: CardView = _card_views[i]
		var norm: float = (float(i) - center_idx) / maxf(1.0, center_idx) if n > 1 else 0.0
		var is_active: bool = (cv.instance_id == _hovered_id or cv.instance_id == _selected_id)

		var target_x: float = start_x + float(i) * step
		if active_idx != -1 and not is_active:
			target_x += -20.0 if i < active_idx else 20.0
		target_x = clampf(target_x, 4.0, maxf(4.0, w - CARD_W - 4.0))

		# Baseline lifted by 12px so even rightmost angled card's bottom gold text stays cleanly inside 720p!
		var arc_y: float = norm * norm * 7.0
		var target_y: float = (h - CARD_H - 14.0) + arc_y
		var target_rot: float = clampf(norm * 4.2, -4.5, 4.5)
		var target_scale: Vector2 = Vector2.ONE
		var target_z: int = i

		if is_active:
			target_y -= 24.0
			target_rot = 0.0
			target_scale = Vector2(1.07, 1.07)
			target_z = 10

		_base_pos[cv.instance_id] = Vector2(target_x, target_y)
		_base_rot[cv.instance_id] = target_rot
		cv.z_index = target_z

		var is_new: bool = (animate and not prev_known.has(cv.instance_id))
		if not animate or not is_inside_tree() or DisplayServer.get_name() == "headless":
			cv.position = Vector2(target_x, target_y)
			cv.size = Vector2(CARD_W, CARD_H)
			cv.rotation_degrees = target_rot
			cv.scale = target_scale
			cv.modulate.a = 1.0
		else:
			if _tweens.has(cv.instance_id):
				var old_tw: Tween = _tweens[cv.instance_id]
				if old_tw != null and old_tw.is_valid():
					old_tw.kill()
			var tw: Tween = cv.create_tween()
			tw.set_ignore_time_scale(true)
			if is_new:
				var local_origin: Vector2 = _deal_origin_global - global_position - Vector2(CARD_W * 0.5, CARD_H * 0.5)
				cv.position = local_origin
				cv.rotation_degrees = -18.0
				cv.scale = Vector2(0.45, 0.45)
				cv.modulate.a = 0.3
				var delay: float = minf(0.32, float(deal_idx) * 0.055)
				deal_idx += 1
				tw.tween_interval(delay)
			tw.set_parallel(true)
			var dur: float = 0.28 if is_new else 0.14
			tw.tween_property(cv, "position", Vector2(target_x, target_y), dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(cv, "rotation_degrees", target_rot, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(cv, "scale", target_scale, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			if is_new:
				tw.tween_property(cv, "modulate:a", 1.0, 0.16)
			elif cv.modulate.a < 0.99:
				tw.tween_property(cv, "modulate:a", 1.0, 0.12)
			_tweens[cv.instance_id] = tw


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_wave_t += delta
	for i: int in range(_card_views.size()):
		var cv: CardView = _card_views[i]
		if not is_instance_valid(cv):
			continue
		if cv.instance_id == _hovered_id or cv.instance_id == _selected_id:
			continue
		if _tweens.has(cv.instance_id):
			var tw: Tween = _tweens[cv.instance_id]
			if tw != null and tw.is_running():
				continue
		if _base_pos.has(cv.instance_id):
			var bp: Vector2 = _base_pos[cv.instance_id]
			var br: float = _base_rot[cv.instance_id]
			var ph: float = _wave_t * 2.1 + float(i) * 0.72
			cv.position = bp + Vector2(0.0, sin(ph) * 2.4)
			cv.rotation_degrees = br + sin(ph * 0.8 + 0.5) * 0.65
