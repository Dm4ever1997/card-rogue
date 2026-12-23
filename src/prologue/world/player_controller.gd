class_name ProloguePlayerController
extends CharacterBody2D

signal step_tick

const SHEET_PATH: String = "res://assets/prologue/sprites/hero_417_sheet.png"
const FRAME_W: int = 96
const FRAME_H: int = 128
const COLS: int = 4
const ROWS: int = 4
const ROW_NAMES: Array[String] = ["down", "left", "right", "up"]
const FOOT_OFFSET: Vector2 = Vector2(0.0, -54.0)

@export var move_speed: float = 225.0

var facing: String = "down"
var input_locked: bool = false
var mouse_walk_enabled: bool = true
var sprite: AnimatedSprite2D = null
var _shadow_node: Node2D = null
var _dust_node: Node2D = null
var _dust_particles: Array[Dictionary] = []
var _dust_accum: float = 0.0
var _step_accum: float = 0.0
var _anim_ready: bool = false
var _mouse_walk_active: bool = false
var _mouse_walk_test_override: bool = false
var _mouse_walk_test_pos: Vector2 = Vector2.ZERO
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	y_sort_enabled = false
	_ensure_visuals_and_collision()


func _ensure_visuals_and_collision() -> void:
	if _anim_ready:
		return
	_anim_ready = true
	_rng.seed = 41705

	var col: CollisionShape2D = CollisionShape2D.new()
	col.name = "FootCollision"
	var shape: CircleShape2D = CircleShape2D.new()
	shape.radius = 15.0
	col.shape = shape
	col.position = Vector2.ZERO
	add_child(col)

	_dust_node = Node2D.new()
	_dust_node.name = "FootDustLayer"
	_dust_node.z_index = -2
	_dust_node.draw.connect(_draw_dust)
	add_child(_dust_node)

	_shadow_node = Node2D.new()
	_shadow_node.name = "ContactShadow"
	_shadow_node.z_index = -1
	_shadow_node.draw.connect(_draw_shadow)
	add_child(_shadow_node)
	_shadow_node.queue_redraw()

	sprite = AnimatedSprite2D.new()
	sprite.name = "HeroSprite"
	sprite.centered = true
	sprite.offset = FOOT_OFFSET
	sprite.sprite_frames = build_hero_sprite_frames()
	add_child(sprite)
	sprite.play("idle_down")


static func build_hero_sprite_frames() -> SpriteFrames:
	var sf: SpriteFrames = SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	var tex: Texture2D = PrologueTheme.load_tex(SHEET_PATH)
	for r: int in range(ROWS):
		var dir_name: String = ROW_NAMES[r]
		var idle_name: String = "idle_" + dir_name
		var walk_name: String = "walk_" + dir_name
		sf.add_animation(idle_name)
		sf.set_animation_loop(idle_name, true)
		sf.set_animation_speed(idle_name, 2.5)
		sf.add_animation(walk_name)
		sf.set_animation_loop(walk_name, true)
		sf.set_animation_speed(walk_name, 8.0)
		if tex != null:
			var f0: AtlasTexture = _make_atlas_frame(tex, 0, r)
			sf.add_frame(idle_name, f0)
			for c: int in range(COLS):
				sf.add_frame(walk_name, _make_atlas_frame(tex, c, r))
	return sf


static func _make_atlas_frame(tex: Texture2D, col: int, row: int) -> AtlasTexture:
	var at: AtlasTexture = AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(float(col * FRAME_W), float(row * FRAME_H), float(FRAME_W), float(FRAME_H))
	return at


func _draw_shadow() -> void:
	if _shadow_node == null:
		return
	var pts: PackedVector2Array = PackedVector2Array()
	var rx: float = 21.0
	var ry: float = 9.0
	for i: int in range(20):
		var a: float = float(i) * TAU / 20.0
		pts.append(Vector2(cos(a) * rx, sin(a) * ry + 2.0))
	_shadow_node.draw_colored_polygon(pts, Color(0.02, 0.04, 0.08, 0.56))


func _draw_dust() -> void:
	if _dust_node == null or _dust_particles.is_empty():
		return
	for d: Dictionary in _dust_particles:
		var t: float = float(d["t"])
		var dur: float = maxf(0.05, float(d["dur"]))
		var u: float = clampf(t / dur, 0.0, 1.0)
		var local_p: Vector2 = to_local(d["world_pos"] as Vector2)
		var rad: float = lerpf(float(d["r0"]), float(d["r1"]), u)
		var alpha: float = (1.0 - u) * (1.0 - u) * float(d["a0"])
		_dust_node.draw_circle(local_p, rad, Color(0.76, 0.74, 0.70, alpha))


func _spawn_foot_dust(move_dir: Vector2) -> void:
	if _dust_particles.size() >= 18:
		_dust_particles.pop_front()
	var jitter: Vector2 = Vector2(_rng.randf_range(-7.0, 7.0), _rng.randf_range(-2.0, 4.0))
	var drift: Vector2 = -move_dir * _rng.randf_range(12.0, 24.0) + Vector2(_rng.randf_range(-8.0, 8.0), -_rng.randf_range(6.0, 16.0))
	_dust_particles.append({
		"world_pos": global_position + jitter,
		"vel": drift,
		"t": 0.0,
		"dur": _rng.randf_range(0.28, 0.42),
		"r0": _rng.randf_range(2.6, 3.8),
		"r1": _rng.randf_range(6.2, 8.8),
		"a0": _rng.randf_range(0.18, 0.28),
	})


func _step_foot_dust(delta: float) -> void:
	if _dust_particles.is_empty():
		return
	var i: int = _dust_particles.size() - 1
	while i >= 0:
		var d: Dictionary = _dust_particles[i]
		var nt: float = float(d["t"]) + delta
		if nt >= float(d["dur"]):
			_dust_particles.remove_at(i)
		else:
			d["t"] = nt
			d["world_pos"] = (d["world_pos"] as Vector2) + (d["vel"] as Vector2) * delta
		i -= 1
	if _dust_node != null:
		_dust_node.queue_redraw()


func get_dust_particle_count() -> int:
	return _dust_particles.size()


func set_mouse_walk_target_for_test(active: bool, world_pos: Vector2 = Vector2.ZERO) -> void:
	_mouse_walk_test_override = active
	_mouse_walk_test_pos = world_pos


func _unhandled_input(ev: InputEvent) -> void:
	if not mouse_walk_enabled or input_locked:
		return
	if ev is InputEventMouseButton:
		var mb: InputEventMouseButton = ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var ps: PrologueStateManager = get_node_or_null("/root/PrologueState") as PrologueStateManager
			if ps == null or not ps.busy:
				_mouse_walk_active = true


func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb: InputEventMouseButton = ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_mouse_walk_active = false


func compute_move_direction(kb_dir: Vector2) -> Vector2:
	if kb_dir.length_squared() > 0.001:
		_mouse_walk_active = false
		return kb_dir
	if not mouse_walk_enabled:
		return Vector2.ZERO
	if _mouse_walk_test_override:
		var diff_t: Vector2 = _mouse_walk_test_pos - global_position
		return diff_t.normalized() if diff_t.length() > 14.0 else Vector2.ZERO
	if _mouse_walk_active:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_mouse_walk_active = false
			return Vector2.ZERO
		var diff_m: Vector2 = get_global_mouse_position() - global_position
		return diff_m.normalized() if diff_m.length() > 14.0 else Vector2.ZERO
	return Vector2.ZERO


func set_facing(dir_name: String) -> void:
	if ROW_NAMES.has(dir_name):
		facing = dir_name
		_play_anim(false)


func teleport_to(world_pos: Vector2, face_dir: String = "") -> void:
	global_position = world_pos
	velocity = Vector2.ZERO
	if face_dir != "" and ROW_NAMES.has(face_dir):
		facing = face_dir
	_play_anim(false)


func _read_move_input() -> Vector2:
	var vx: float = 0.0
	var vy: float = 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		vx -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		vx += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		vy -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		vy += 1.0
	var v: Vector2 = Vector2(vx, vy)
	if v.length_squared() > 0.001:
		v = v.normalized()
	return v


func _physics_process(delta: float) -> void:
	_step_foot_dust(delta)
	var ps: PrologueStateManager = get_node_or_null("/root/PrologueState") as PrologueStateManager
	var st_busy: bool = ps.busy if ps != null else false
	if input_locked or st_busy:
		_mouse_walk_active = false
		velocity = Vector2.ZERO
		_dust_accum = 0.0
		_play_anim(false)
		return
	var dir: Vector2 = compute_move_direction(_read_move_input())
	velocity = dir * move_speed
	if dir.length_squared() > 0.001:
		if absf(dir.x) > absf(dir.y) * 1.05:
			facing = "right" if dir.x > 0.0 else "left"
		else:
			facing = "down" if dir.y > 0.0 else "up"
		move_and_slide()
		position.x = clampf(position.x, 28.0, 1892.0)
		position.y = clampf(position.y, 48.0, 1052.0)
		_play_anim(true)
		_dust_accum += delta
		if _dust_accum >= 0.11:
			_dust_accum = 0.0
			_spawn_foot_dust(dir)
			if _dust_node != null:
				_dust_node.queue_redraw()
		_step_accum += delta
		if _step_accum >= 0.31:
			_step_accum = 0.0
			step_tick.emit()
	else:
		_dust_accum = 0.06
		_step_accum = 0.22
		_play_anim(false)


func _play_anim(moving: bool) -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	var target: String = ("walk_" if moving else "idle_") + facing
	if sprite.sprite_frames.has_animation(target) and sprite.animation != target:
		sprite.play(target)
