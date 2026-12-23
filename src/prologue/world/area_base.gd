class_name PrologueAreaBase
extends Node2D

signal interact_requested(hotspot_id: String, meta: Dictionary)
signal proximity_triggered(hotspot_id: String, meta: Dictionary)

const MAP_WIDTH: float = 1920.0
const MAP_HEIGHT: float = 1080.0

var area_id: String = ""
var bg_path: String = ""
var primary_light_pos: Vector2 = Vector2(960.0, 420.0)
var primary_light_color: Color = Color(1.0, 0.84, 0.56, 0.22)
var primary_light_radius: float = 420.0
var particle_mode: String = "dust" # dust | steam | wind | warm_dust | sparks | mist
var blackout_factor: float = 0.0

var bg_sprite: Sprite2D = null
var wall_body: StaticBody2D = null
var y_sort_layer: Node2D = null
var lighting_layer: Node2D = null
var foreground_layer: Node2D = null
var _primary_light_sprite: Sprite2D = null
var _exit_light_sprite: Sprite2D = null
var _light_tex: GradientTexture2D = null

var actors: Dictionary[String, PrologueMapActor] = {}
var interactables: Array[Dictionary] = []
var spawn_points: Dictionary[String, Vector2] = {}
var _fg_occluders: Array[Dictionary] = []
var _particles: Array[Dictionary] = []
var _atmo_t: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _nearest_id: String = ""
var _built: bool = false


func _ready() -> void:
	if not _built:
		build_area()


func build_area() -> void:
	if _built:
		return
	_built = true
	_configure_area_meta()
	_rng.seed = abs(area_id.hash()) + 3981

	bg_sprite = Sprite2D.new()
	bg_sprite.name = "Background"
	bg_sprite.centered = false
	bg_sprite.z_index = -10
	if bg_path != "":
		bg_sprite.texture = PrologueTheme.load_tex(bg_path)
	add_child(bg_sprite)

	wall_body = StaticBody2D.new()
	wall_body.name = "CollisionWalls"
	add_child(wall_body)
	_build_outer_frame_walls()
	_build_area_collisions()

	y_sort_layer = Node2D.new()
	y_sort_layer.name = "YSortLayer"
	y_sort_layer.y_sort_enabled = true
	y_sort_layer.z_index = 0
	add_child(y_sort_layer)

	_build_area_entities()

	foreground_layer = Node2D.new()
	foreground_layer.name = "ForegroundLayer"
	foreground_layer.z_index = 12
	foreground_layer.draw.connect(_draw_foreground)
	add_child(foreground_layer)
	_build_foreground_occluders()

	lighting_layer = Node2D.new()
	lighting_layer.name = "LightingLayer"
	lighting_layer.z_index = 18
	lighting_layer.draw.connect(_draw_lighting_and_particles)
	add_child(lighting_layer)
	_build_smooth_light_sprites()
	_init_particles()


func _configure_area_meta() -> void:
	pass


func _build_area_collisions() -> void:
	pass


func _build_area_entities() -> void:
	pass


func _build_foreground_occluders() -> void:
	pass


func refresh_visual_state(_p_state: PrologueStateManager) -> void:
	pass


func _build_outer_frame_walls() -> void:
	add_wall_rect(Rect2(-40.0, -40.0, MAP_WIDTH + 80.0, 44.0))
	add_wall_rect(Rect2(-40.0, MAP_HEIGHT - 4.0, MAP_WIDTH + 80.0, 44.0))
	add_wall_rect(Rect2(-40.0, 0.0, 44.0, MAP_HEIGHT))
	add_wall_rect(Rect2(MAP_WIDTH - 4.0, 0.0, 44.0, MAP_HEIGHT))


func add_wall_rect(r: Rect2) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		r.position,
		Vector2(r.end.x, r.position.y),
		r.end,
		Vector2(r.position.x, r.end.y),
	])
	add_wall_polygon(pts)


func add_wall_polygon(pts: PackedVector2Array) -> void:
	if wall_body == null or pts.size() < 3:
		return
	var poly: CollisionPolygon2D = CollisionPolygon2D.new()
	poly.polygon = pts
	wall_body.add_child(poly)


func add_fg_beam(rect: Rect2, col: Color = Color(0.08, 0.11, 0.16, 0.85)) -> void:
	_fg_occluders.append({ "rect": rect, "color": col, "alpha": 0.85 })


func register_spawn(sp_id: String, pos: Vector2) -> void:
	spawn_points[sp_id] = pos


func get_spawn_position(sp_id: String) -> Vector2:
	if spawn_points.has(sp_id):
		return spawn_points[sp_id]
	if spawn_points.has("start"):
		return spawn_points["start"]
	if not spawn_points.is_empty():
		var first_key: String = spawn_points.keys()[0]
		return spawn_points[first_key]
	return Vector2(200.0, 860.0)


func add_actor(id: String, pos: Vector2, actor: PrologueMapActor) -> PrologueMapActor:
	actor.name = "Actor_" + id
	actor.position = pos
	y_sort_layer.add_child(actor)
	actors[id] = actor
	return actor


func add_interactable(
	id: String,
	pos: Vector2,
	radius: float,
	trigger: String,
	prompt: String,
	meta: Dictionary = {},
	actor: PrologueMapActor = null
) -> void:
	interactables.append({
		"id": id,
		"pos": pos,
		"radius": radius,
		"trigger": trigger, # "interact" | "proximity"
		"prompt": prompt,
		"meta": meta,
		"actor": actor,
		"active": true,
	})


func set_interactable_active(id: String, is_active: bool) -> void:
	for item: Dictionary in interactables:
		if str(item["id"]) == id:
			item["active"] = is_active


func set_interactable_prompt(id: String, new_prompt: String) -> void:
	for item: Dictionary in interactables:
		if str(item["id"]) == id:
			item["prompt"] = new_prompt


func get_collision_polygon_count() -> int:
	if wall_body == null:
		return 0
	var cnt: int = 0
	for ch: Node in wall_body.get_children():
		if ch is CollisionPolygon2D:
			cnt += 1
	return cnt


func get_background_texture() -> Texture2D:
	return bg_sprite.texture if bg_sprite != null else null


func get_actor(id: String) -> PrologueMapActor:
	return actors.get(id, null)


func update_player_proximity(player_pos: Vector2, allow_triggers: bool) -> Dictionary:
	# Update foreground occlusion fade (35% when player stands behind beam)
	var fg_changed: bool = false
	for occ: Dictionary in _fg_occluders:
		var r: Rect2 = occ["rect"] as Rect2
		var target_a: float = 0.35 if r.grow(28.0).has_point(player_pos) else 0.82
		if absf(float(occ["alpha"]) - target_a) > 0.02:
			occ["alpha"] = target_a
			fg_changed = true
	if fg_changed and foreground_layer != null:
		foreground_layer.queue_redraw()

	# Check auto proximity triggers first (only when not busy)
	if allow_triggers:
		for item: Dictionary in interactables:
			if not bool(item["active"]):
				continue
			if str(item["trigger"]) != "proximity":
				continue
			var p: Vector2 = item["pos"] as Vector2
			var rad: float = float(item["radius"])
			if player_pos.distance_to(p) <= rad:
				proximity_triggered.emit(str(item["id"]), item["meta"] as Dictionary)
				return {}

	# Find nearest manual interactable
	var best: Dictionary = {}
	var best_dist: float = 1e9
	for item: Dictionary in interactables:
		if not bool(item["active"]):
			continue
		if str(item["trigger"]) != "interact":
			continue
		var p: Vector2 = item["pos"] as Vector2
		var rad: float = float(item["radius"])
		var d: float = player_pos.distance_to(p)
		if d <= rad and d < best_dist:
			best_dist = d
			best = item

	var new_nearest: String = str(best.get("id", ""))
	if new_nearest != _nearest_id:
		_nearest_id = new_nearest
		for item: Dictionary in interactables:
			var act: PrologueMapActor = item.get("actor", null) as PrologueMapActor
			if act != null and is_instance_valid(act):
				act.set_highlighted(str(item["id"]) == _nearest_id and bool(item["active"]))
	return best


func trigger_nearest_interact(player_pos: Vector2) -> bool:
	var best: Dictionary = update_player_proximity(player_pos, false)
	if best.is_empty():
		return false
	interact_requested.emit(str(best["id"]), best["meta"] as Dictionary)
	return true


func get_active_objective_target(p_state: PrologueStateManager) -> Vector2:
	# Override in child areas to point HUD directional indicator toward current main objective
	var _unused: PrologueStateManager = p_state
	return Vector2(-1.0, -1.0)


func _build_smooth_light_sprites() -> void:
	var grad: Gradient = Gradient.new()
	grad.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	grad.offsets = PackedFloat32Array([0.0, 0.22, 0.48, 0.74, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.70),
		Color(1.0, 1.0, 1.0, 0.30),
		Color(1.0, 1.0, 1.0, 0.08),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	_light_tex = GradientTexture2D.new()
	_light_tex.width = 256
	_light_tex.height = 256
	_light_tex.fill = GradientTexture2D.FILL_RADIAL
	_light_tex.fill_from = Vector2(0.5, 0.5)
	_light_tex.fill_to = Vector2(0.5, 0.0)
	_light_tex.gradient = grad

	var add_mat: CanvasItemMaterial = CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	_primary_light_sprite = Sprite2D.new()
	_primary_light_sprite.name = "PrimaryLightPool"
	_primary_light_sprite.texture = _light_tex
	_primary_light_sprite.material = add_mat
	_primary_light_sprite.position = primary_light_pos
	var diam_scale: float = (primary_light_radius * 2.0) / 256.0
	_primary_light_sprite.scale = Vector2(diam_scale, diam_scale)
	_primary_light_sprite.modulate = Color(primary_light_color.r, primary_light_color.g, primary_light_color.b, primary_light_color.a * 1.15)
	lighting_layer.add_child(_primary_light_sprite)

	if area_id == "p1_pipe":
		_exit_light_sprite = Sprite2D.new()
		_exit_light_sprite.name = "ExitEmergencyGlow"
		_exit_light_sprite.texture = _light_tex
		_exit_light_sprite.material = add_mat
		_exit_light_sprite.position = Vector2(1755.0, 540.0)
		_exit_light_sprite.scale = Vector2(1.05, 1.05)
		_exit_light_sprite.modulate = Color(0.20, 0.92, 0.58, 0.0)
		lighting_layer.add_child(_exit_light_sprite)


func _init_particles() -> void:
	_particles = []
	var count: int = 38
	for _i: int in range(count):
		_particles.append({
			"x": _rng.randf_range(0.0, MAP_WIDTH),
			"y": _rng.randf_range(0.0, MAP_HEIGHT),
			"vx": _rng.randf_range(-12.0, 18.0),
			"vy": _rng.randf_range(-16.0, -4.0),
			"sz": _rng.randf_range(1.6, 4.2),
			"a": _rng.randf_range(0.14, 0.44),
			"ph": _rng.randf_range(0.0, TAU),
		})


func _process(delta: float) -> void:
	_atmo_t += delta
	for pt: Dictionary in _particles:
		var vx: float = float(pt["vx"])
		var vy: float = float(pt["vy"])
		if particle_mode == "wind":
			vx = 56.0
			vy = -8.0
		elif particle_mode == "sparks":
			vx = sin(_atmo_t * 2.0 + float(pt["ph"])) * 18.0
			vy = 26.0
		elif particle_mode == "mist":
			vx = 18.0
			vy = -5.0
		pt["x"] = fposmod(float(pt["x"]) + vx * delta, MAP_WIDTH)
		pt["y"] = fposmod(float(pt["y"]) + vy * delta, MAP_HEIGHT)
	if lighting_layer != null:
		lighting_layer.queue_redraw()


func _draw_foreground() -> void:
	if foreground_layer == null:
		return
	for occ: Dictionary in _fg_occluders:
		var r: Rect2 = occ["rect"] as Rect2
		var base_c: Color = occ["color"] as Color
		var a: float = float(occ["alpha"])
		foreground_layer.draw_rect(r, Color(base_c.r, base_c.g, base_c.b, a))
		foreground_layer.draw_rect(r, Color(0.55, 0.45, 0.30, a * 0.45), false, 1.5)


func _draw_lighting_and_particles() -> void:
	if lighting_layer == null:
		return
	# 1. Smooth radial GradientTexture2D primary light pool (zero concentric ring banding)
	var flicker: float = 0.94 + 0.06 * sin(_atmo_t * 3.1)
	var lc: Color = primary_light_color
	var dim_mult: float = 1.0 - clampf(blackout_factor, 0.0, 0.88)
	if _primary_light_sprite != null:
		_primary_light_sprite.position = primary_light_pos
		var diam_scale: float = (primary_light_radius * 2.0) / 256.0
		_primary_light_sprite.scale = Vector2(diam_scale, diam_scale)
		_primary_light_sprite.modulate = Color(lc.r, lc.g, lc.b, clampf(lc.a * 1.15 * flicker * dim_mult, 0.0, 0.55))
	if _exit_light_sprite != null:
		_exit_light_sprite.modulate = Color(0.20, 0.92, 0.58, 0.34 * blackout_factor)

	# 2. Environmental particles
	var pcol: Color = Color(0.84, 0.90, 0.96)
	if particle_mode == "warm_dust":
		pcol = Color(1.0, 0.82, 0.50)
	elif particle_mode == "sparks":
		pcol = Color(1.0, 0.65, 0.25)
	elif particle_mode == "wind":
		pcol = Color(0.68, 0.88, 1.0)
	elif particle_mode == "mist":
		pcol = Color(0.82, 0.93, 1.0)

	for pt: Dictionary in _particles:
		var pos: Vector2 = Vector2(float(pt["x"]), float(pt["y"]))
		var sz: float = float(pt["sz"])
		var a: float = float(pt["a"]) * (0.65 + 0.35 * sin(_atmo_t * 2.2 + float(pt["ph"])))
		if particle_mode == "wind":
			lighting_layer.draw_line(pos, pos + Vector2(sz * 6.5, -sz * 0.8), Color(pcol.r, pcol.g, pcol.b, a * 0.7), 1.4)
		elif particle_mode == "mist":
			lighting_layer.draw_circle(pos, sz * 6.0, Color(pcol.r, pcol.g, pcol.b, a * 0.16))
		else:
			lighting_layer.draw_circle(pos, sz, Color(pcol.r, pcol.g, pcol.b, a))

	# 3. Blackout darkness overlay (P1 after opening box_312)
	if blackout_factor > 0.01:
		lighting_layer.draw_rect(Rect2(0.0, 0.0, MAP_WIDTH, MAP_HEIGHT), Color(0.01, 0.02, 0.04, blackout_factor * 0.72))
