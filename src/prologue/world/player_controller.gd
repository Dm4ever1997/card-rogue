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
var sprite: AnimatedSprite2D = null
var _shadow_node: Node2D = null
var _step_accum: float = 0.0
var _anim_ready: bool = false


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	y_sort_enabled = false
	_ensure_visuals_and_collision()


func _ensure_visuals_and_collision() -> void:
	if _anim_ready:
		return
	_anim_ready = true

	var col: CollisionShape2D = CollisionShape2D.new()
	col.name = "FootCollision"
	var shape: CircleShape2D = CircleShape2D.new()
	shape.radius = 15.0
	col.shape = shape
	col.position = Vector2.ZERO
	add_child(col)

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
	var ps: PrologueStateManager = get_node_or_null("/root/PrologueState") as PrologueStateManager
	var st_busy: bool = ps.busy if ps != null else false
	if input_locked or st_busy:
		velocity = Vector2.ZERO
		_play_anim(false)
		return
	var dir: Vector2 = _read_move_input()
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
		_step_accum += delta
		if _step_accum >= 0.31:
			_step_accum = 0.0
			step_tick.emit()
	else:
		_step_accum = 0.22
		_play_anim(false)


func _play_anim(moving: bool) -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	var target: String = ("walk_" if moving else "idle_") + facing
	if sprite.sprite_frames.has_animation(target) and sprite.animation != target:
		sprite.play(target)
