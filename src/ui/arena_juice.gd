class_name ArenaJuice
extends Node

@export var decay: float = 2.2
@export var max_offset: Vector2 = Vector2(12.0, 8.0)
@export var strength: float = 0.95

var reduce_shake: bool = false
var reduce_flash: bool = false
var trauma: float = 0.0

var _target: Control = null
var _t: float = 0.0
var _last_usec: int = 0
var _hitstop_until: int = 0
var _hitstop_cooldown_until: int = 0
var _previous_time_scale: float = 1.0
var _kick_offset: Vector2 = Vector2.ZERO
var _zoom_tween: Tween = null


func bind_target(ctrl: Control) -> void:
	_target = ctrl
	if is_instance_valid(_target):
		_target.offset_transform_enabled = true
		_target.pivot_offset_ratio = Vector2(0.5, 0.5)
		_target.offset_transform_position = Vector2.ZERO
		_target.offset_transform_scale = Vector2.ONE


func set_reduce_shake(enabled: bool) -> void:
	reduce_shake = enabled
	if reduce_shake:
		reset_now()


func add_trauma(amount: float) -> void:
	if reduce_shake or amount <= 0.0:
		return
	if trauma <= 0.0 and _kick_offset.length_squared() < 0.01:
		_last_usec = Time.get_ticks_usec()
	trauma = minf(trauma + amount, 1.0)


func add_kick(dir: Vector2) -> void:
	if reduce_shake:
		return
	if trauma <= 0.0 and _kick_offset.length_squared() < 0.01:
		_last_usec = Time.get_ticks_usec()
	_kick_offset = (_kick_offset + dir).limit_length(22.0)


func punch_zoom(amount: float = 0.032, duration: float = 0.22) -> void:
	if reduce_shake or amount <= 0.0 or not is_instance_valid(_target) or not is_inside_tree():
		return
	if DisplayServer.get_name() == "headless":
		return
	if _zoom_tween != null and _zoom_tween.is_valid():
		_zoom_tween.kill()
	_target.pivot_offset_ratio = Vector2(0.5, 0.5)
	_target.offset_transform_scale = Vector2(1.0 + amount, 1.0 + amount)
	_zoom_tween = create_tween()
	_zoom_tween.set_ignore_time_scale(true)
	_zoom_tween.tween_property(_target, "offset_transform_scale", Vector2.ONE, maxf(0.08, duration)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func hit_stop(duration: float = 0.045, slow: float = 0.12) -> void:
	if reduce_shake or duration <= 0.0 or not is_inside_tree():
		return
	if DisplayServer.get_name() == "headless":
		return
	var now: int = Time.get_ticks_usec()
	# Prevent multi-hit lockups by enforcing a brief cooldown between distinct hit-stops
	if _hitstop_until == 0 and now < _hitstop_cooldown_until:
		return
	var capped: float = minf(duration, 0.11)
	if _hitstop_until == 0:
		_previous_time_scale = Engine.time_scale
	_hitstop_until = maxi(_hitstop_until, now + ceili(capped * 1000000.0))
	_hitstop_cooldown_until = _hitstop_until + 90000
	Engine.time_scale = minf(Engine.time_scale, maxf(slow, 0.04))


func _restore_time_scale() -> void:
	if _hitstop_until > 0:
		Engine.time_scale = _previous_time_scale
		_hitstop_until = 0


func reset_now() -> void:
	trauma = 0.0
	_kick_offset = Vector2.ZERO
	_hitstop_cooldown_until = 0
	_restore_time_scale()
	if _zoom_tween != null and _zoom_tween.is_valid():
		_zoom_tween.kill()
		_zoom_tween = null
	if is_instance_valid(_target):
		_target.offset_transform_position = Vector2.ZERO
		_target.offset_transform_scale = Vector2.ONE


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	if _hitstop_until > 0 and now >= _hitstop_until:
		_restore_time_scale()

	if trauma <= 0.0 and _kick_offset.length_squared() < 0.04:
		return
	if reduce_shake or not is_instance_valid(_target):
		trauma = 0.0
		_kick_offset = Vector2.ZERO
		if is_instance_valid(_target):
			_target.offset_transform_position = Vector2.ZERO
		return
	var dt: float = clampf(float(now - _last_usec) / 1000000.0, 0.0, 0.05)
	_last_usec = now
	trauma = maxf(trauma - decay * dt, 0.0)
	_kick_offset = _kick_offset.lerp(Vector2.ZERO, clampf(dt * 14.0, 0.0, 1.0))
	if trauma <= 0.0 and _kick_offset.length_squared() < 0.04:
		_kick_offset = Vector2.ZERO
		_target.offset_transform_position = Vector2.ZERO
		return
	var shake: float = trauma * trauma * strength
	_t += dt * 36.0
	_target.offset_transform_position = _kick_offset + Vector2(
		sin(_t * 1.7) * max_offset.x * shake,
		sin(_t * 2.3) * max_offset.y * shake
	)


func spawn_popup(parent: Control, text: String, color: Color) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_outline_color", Color("#020617"))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.z_index = 20
	parent.add_child(lbl)
	var base_pos: Vector2 = Vector2(maxf(8.0, parent.size.x * 0.5 - 110.0), maxf(8.0, parent.size.y * 0.35))
	lbl.position = base_pos
	lbl.size = Vector2(220.0, 28.0)

	var tw: Tween = lbl.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", base_pos.y - 42.0, 0.72).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.72).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(lbl.queue_free)


func _exit_tree() -> void:
	reset_now()
