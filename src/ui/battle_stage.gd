class_name BattleStage
extends Control

signal tile_clicked(tile_index: int)
signal tile_hovered(tile_index: int)

const GRID_W: int = 6
const GRID_H: int = 3
const GRID_SIZE: int = 18
const ROW_LABELS: Array[String] = ["后排", "中排", "前排"]
const SAFE_TOP_Y: float = 170.0 # below top bar (0..54) + unit info bar (58..166)
const SAFE_BOTTOM_PAD: float = 240.0 # bottom hand console is 236 px tall
const OCCLUDER_ALPHA: float = 0.32

# Explicit Stage Z-Index hierarchy (within _arena_panel.z_index = 0)
const Z_BG: int = 0
const Z_BACK_ATMO: int = 1
const Z_GRID: int = 2
const Z_GROUND_FX: int = 3
const Z_SUMMONS: int = 4
const Z_UNIT_BASE: int = 5 # rows y=0..2 -> 5, 6, 7
const Z_UNIT_ACTING: int = 8
const Z_UNIT_HOVER: int = 9
const Z_FRONT_ATMO: int = 10

## Per-backdrop floor calibration (normalised to the backdrop image): the 6x3 battlefield quad
## tl/tr = far (back row) corners, bl/br = near (front row) corners; `v` = row boundaries in depth.
## Calibrated offline with a PIL overlay (see docs/CHANGELOG-2026-12-23-2d-grid.md). Changing a
## backdrop image REQUIRES re-calibrating its entry here.
const BG_GRID: Dictionary = {
	"bg_zone1_dock_2d": { "tl": Vector2(0.10, 0.39), "tr": Vector2(0.90, 0.39), "bl": Vector2(0.03, 0.665), "br": Vector2(0.97, 0.665), "v": [0.0, 0.30, 0.63, 1.0] },
	"bg_zone2_smelter_2d": { "tl": Vector2(0.10, 0.445), "tr": Vector2(0.90, 0.445), "bl": Vector2(0.03, 0.665), "br": Vector2(0.97, 0.665), "v": [0.0, 0.30, 0.63, 1.0] },
	"bg_zone2_gale_shaft_2d": { "tl": Vector2(0.10, 0.465), "tr": Vector2(0.90, 0.465), "bl": Vector2(0.03, 0.665), "br": Vector2(0.97, 0.665), "v": [0.0, 0.30, 0.63, 1.0] },
	"bg_zone3_arbiter_2d": { "tl": Vector2(0.12, 0.43), "tr": Vector2(0.88, 0.43), "bl": Vector2(0.04, 0.665), "br": Vector2(0.96, 0.665), "v": [0.0, 0.30, 0.63, 1.0] },
	"bg_prologue_p2_homes": { "tl": Vector2(0.10, 0.51), "tr": Vector2(0.90, 0.51), "bl": Vector2(0.03, 0.67), "br": Vector2(0.97, 0.67), "v": [0.0, 0.30, 0.63, 1.0] },
	"bg_prologue_p4_market": { "tl": Vector2(0.10, 0.405), "tr": Vector2(0.90, 0.405), "bl": Vector2(0.03, 0.665), "br": Vector2(0.97, 0.665), "v": [0.0, 0.30, 0.63, 1.0] },
	"bg_prologue_p5_dock": { "tl": Vector2(0.10, 0.405), "tr": Vector2(0.90, 0.405), "bl": Vector2(0.03, 0.665), "br": Vector2(0.97, 0.665), "v": [0.0, 0.30, 0.63, 1.0] },
	"bg_prologue_p6_launch": { "tl": Vector2(0.10, 0.52), "tr": Vector2(0.90, 0.52), "bl": Vector2(0.03, 0.67), "br": Vector2(0.97, 0.67), "v": [0.0, 0.30, 0.63, 1.0] },
}
const BG_GRID_DEFAULT: Dictionary = { "tl": Vector2(0.10, 0.42), "tr": Vector2(0.90, 0.42), "bl": Vector2(0.03, 0.665), "br": Vector2(0.97, 0.665), "v": [0.0, 0.30, 0.63, 1.0] }

const UNIT_HEIGHT_SCALE: Dictionary = {
	"barrel": 0.56,
	"force_wall": 0.74,
	"hound_unit": 0.58,
	"raider_unit": 0.84,
	"riot_unit": 0.86,
	"mortar_unit": 0.82,
	"417": 0.94,
	"rail_enforcer": 0.96,
	"steam_walker": 1.00,
	"boss_phase_hunter": 1.02,
	"boss_sweeper": 1.04,
	"boss_arbiter": 1.10,
	"boss_smelter": 1.12,
}

var _state: BattleState = null
var _bg_rect: TextureRect = null
var _bg_mat: ShaderMaterial = null
var _back_atmo: Control = null
var _stage_overlay: Control = null
var _front_fx_overlay: Control = null
var _front_atmo: Control = null
var _summon_holder: Control = null
var _tokens: Dictionary[String, UnitToken] = {}
var _legal_tiles: Array[int] = []
var _is_targeting: bool = false
var _hover_tile: int = -1
var _hovered_enemy_uid: int = -1
var _danger_dmg_map: Dictionary[int, int] = {}
var _preview_push_delta: int = 0
var _preview_push_tile: int = -1
var _hover_unit_key: String = ""
var _layout_mode: String = ""

var _active_enemy_uid: int = -1
var _active_enemy_tiles: Array[int] = []
var _active_action_bubble: String = ""
var _active_is_pursuit: bool = false
var _active_move_dest: int = -1
var _preview_tile_overrides: Dictionary[int, Dictionary] = {}

var _anim_t: float = 0.0
var _combo_step: int = 0
var _intro_bg_tween: Tween = null
var _fx_glow_tex: GradientTexture2D = null
var _back_particles: Array[Dictionary] = []
var _front_particles: Array[Dictionary] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(960.0, 360.0)

	_bg_rect = TextureRect.new()
	_bg_rect.z_index = Z_BG
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg_sh: Shader = load("res://src/shaders/stage_atmosphere.gdshader") as Shader
	if bg_sh != null:
		_bg_mat = ShaderMaterial.new()
		_bg_mat.shader = bg_sh
		_bg_rect.material = _bg_mat
	add_child(_bg_rect)

	# Depth layer 1: atmospheric haze, wind streaks & drifting dust BEHIND characters
	_back_atmo = Control.new()
	_back_atmo.name = "BackAtmosphere"
	_back_atmo.z_index = Z_BACK_ATMO
	_back_atmo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back_atmo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_back_atmo.draw.connect(_draw_back_atmosphere)
	add_child(_back_atmo)

	# Depth layer 2: seamless floor fade + diegetic brass deck seams & danger telegraphs
	var fx_bg: Control = Control.new()
	fx_bg.name = "StageDrawLayer"
	fx_bg.z_index = Z_GRID
	fx_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx_bg.draw.connect(_draw_stage_overlay)
	add_child(fx_bg)
	_stage_overlay = fx_bg

	_summon_holder = Control.new()
	_summon_holder.z_index = Z_SUMMONS
	_summon_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_summon_holder.position = Vector2(28.0, 170.0)
	_summon_holder.size = Vector2(260.0, 92.0)
	add_child(_summon_holder)

	_rng.seed = 2026
	var fx_grad: Gradient = Gradient.new()
	fx_grad.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	fx_grad.offsets = PackedFloat32Array([0.0, 0.28, 0.62, 1.0])
	fx_grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.58),
		Color(1.0, 1.0, 1.0, 0.16),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	_fx_glow_tex = GradientTexture2D.new()
	_fx_glow_tex.width = 128
	_fx_glow_tex.height = 128
	_fx_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	_fx_glow_tex.fill_from = Vector2(0.5, 0.5)
	_fx_glow_tex.fill_to = Vector2(0.5, 0.0)
	_fx_glow_tex.gradient = fx_grad
	for _i: int in range(64):
		_back_particles.append(_make_particle(true))
	for _j: int in range(48):
		_front_particles.append(_make_particle(false))


func _make_particle(is_back: bool) -> Dictionary:
	return {
		"x": _rng.randf(),
		"y": _rng.randf(),
		"spd": _rng.randf_range(0.05, 0.22) if is_back else _rng.randf_range(0.11, 0.34),
		"sz": _rng.randf_range(1.4, 3.8) if is_back else _rng.randf_range(2.2, 5.2),
		"ph": _rng.randf_range(0.0, TAU),
		"kind": _rng.randi() % 3,
	}


func get_backdrop_texture() -> Texture2D:
	return _bg_rect.texture if _bg_rect != null else null


# ---------------------------------------------------------------------------
# Layout profile (CARD_ROGUE_LAYOUT = A | B | C, default C)
# ---------------------------------------------------------------------------

func get_layout_mode() -> String:
	if _layout_mode == "":
		var env: String = OS.get_environment("CARD_ROGUE_LAYOUT").strip_edges().to_upper()
		_layout_mode = env if env in ["A", "B", "C"] else "C"
	return _layout_mode


func _layout_profile() -> Dictionary:
	match get_layout_mode():
		"A":
			return { "id": "A", "token_scale": 0.94, "row_scale_min": 0.80, "body_frac": 0.30 }
		"B":
			return { "id": "B", "token_scale": 0.86, "row_scale_min": 0.75, "body_frac": 0.30 }
	return { "id": "C", "token_scale": 0.80, "row_scale_min": 0.70, "body_frac": 0.30 }


func get_row_label_texts() -> Array[String]:
	return ROW_LABELS.duplicate()


# ---------------------------------------------------------------------------
# Perspective grid geometry (per-backdrop BG_GRID mapped through the cover-fit backdrop)
# ---------------------------------------------------------------------------

func get_backdrop_key() -> String:
	var tex: Texture2D = _bg_rect.texture if _bg_rect != null else null
	if tex == null or tex.resource_path == "":
		return ""
	return tex.resource_path.get_file().get_basename()


func _bg_grid_cfg() -> Dictionary:
	return BG_GRID.get(get_backdrop_key(), BG_GRID_DEFAULT) as Dictionary


## Maps a point normalised to the backdrop image into stage-local pixels (STRETCH_KEEP_ASPECT_COVERED).
func bg_norm_to_local(n: Vector2) -> Vector2:
	var tex: Texture2D = _bg_rect.texture if _bg_rect != null else null
	var ts: Vector2 = tex.get_size() if tex != null else Vector2(1672.0, 941.0)
	if ts.x <= 0.0 or ts.y <= 0.0 or size.x <= 0.0 or size.y <= 0.0:
		return n * size
	var sc: float = maxf(size.x / ts.x, size.y / ts.y)
	var drawn: Vector2 = ts * sc
	var off: Vector2 = (size - drawn) * 0.5
	return off + n * drawn


## Screen-space corners [tl, tr, bl, br] of the whole battlefield, squeezed into the HUD safe band.
func _grid_corners() -> Array[Vector2]:
	var cfg: Dictionary = _bg_grid_cfg()
	var tl: Vector2 = bg_norm_to_local(cfg["tl"] as Vector2)
	var c_tr: Vector2 = bg_norm_to_local(cfg["tr"] as Vector2)
	var bl: Vector2 = bg_norm_to_local(cfg["bl"] as Vector2)
	var br: Vector2 = bg_norm_to_local(cfg["br"] as Vector2)
	var safe_bot: float = maxf(SAFE_TOP_Y + 140.0, size.y - SAFE_BOTTOM_PAD)
	var top_y: float = minf(tl.y, c_tr.y)
	var bot_y: float = maxf(bl.y, br.y)
	if bot_y > safe_bot and bot_y > top_y + 1.0:
		# Ultra-wide viewports crop the backdrop vertically: compress depth so the front row stays visible.
		var k: float = maxf(0.35, (safe_bot - top_y) / (bot_y - top_y))
		bl.y = top_y + (bl.y - top_y) * k
		br.y = top_y + (br.y - top_y) * k
	return [tl, c_tr, bl, br]


func _row_bounds() -> Array[float]:
	var out: Array[float] = []
	for vv: Variant in (_bg_grid_cfg().get("v", [0.0, 0.30, 0.63, 1.0]) as Array):
		out.append(float(vv))
	while out.size() < GRID_H + 1:
		out.append(1.0)
	return out


## u = 0..1 across the battlefield (left to right), v = 0..1 in depth (back to front).
func grid_point(u: float, v: float) -> Vector2:
	var c: Array[Vector2] = _grid_corners()
	var left: Vector2 = c[0].lerp(c[2], v)
	var right: Vector2 = c[1].lerp(c[3], v)
	return left.lerp(right, u)


func _tile_xy(tile_idx: int) -> Vector2i:
	var t: int = clampi(tile_idx, 0, GRID_SIZE - 1)
	var x: int = t % GRID_W
	return Vector2i(x, int(float(t - x) / float(GRID_W)))


## Tile quad corners in stage-local space: [top-left, top-right, bottom-right, bottom-left].
func get_tile_quad(tile_idx: int) -> PackedVector2Array:
	var p: Vector2i = _tile_xy(tile_idx)
	var vb: Array[float] = _row_bounds()
	var u0: float = float(p.x) / float(GRID_W)
	var u1: float = float(p.x + 1) / float(GRID_W)
	return PackedVector2Array([
		grid_point(u0, vb[p.y]), grid_point(u1, vb[p.y]),
		grid_point(u1, vb[p.y + 1]), grid_point(u0, vb[p.y + 1]),
	])


func get_tile_rect(tile_idx: int) -> Rect2:
	var q: PackedVector2Array = get_tile_quad(tile_idx)
	var r: Rect2 = Rect2(q[0], Vector2.ZERO)
	for pt: Vector2 in q:
		r = r.expand(pt)
	return r


## Foot anchor (floor centre) of a tile in stage-local space.
func get_tile_foot_local(tile_idx: int) -> Vector2:
	var p: Vector2i = _tile_xy(tile_idx)
	var vb: Array[float] = _row_bounds()
	return grid_point((float(p.x) + 0.5) / float(GRID_W), (vb[p.y] + vb[p.y + 1]) * 0.5)


func get_tile_floor_global(tile_idx: int) -> Vector2:
	return global_position + get_tile_foot_local(tile_idx)


## Body-centre point above a tile (used by VFX, aim arrows and card launch targets).
func get_tile_center_global(tile_idx: int) -> Vector2:
	var t: int = clampi(tile_idx, 0, GRID_SIZE - 1)
	return global_position + get_tile_foot_local(t) - Vector2(0.0, _body_h_for(t, "") * 0.45)


func _row_scale(tile_idx: int) -> float:
	var prof: Dictionary = _layout_profile()
	var p: Vector2i = _tile_xy(tile_idx)
	var vb: Array[float] = _row_bounds()
	var depth: float = (vb[p.y] + vb[p.y + 1]) * 0.5
	return lerpf(float(prof["row_scale_min"]), 1.0, depth)


func _body_h_for(tile_idx: int, def_id: String) -> float:
	var prof: Dictionary = _layout_profile()
	var scale_h: float = float(UNIT_HEIGHT_SCALE.get(def_id, 0.90))
	var base_h: float = clampf(size.y * float(prof["body_frac"]), 150.0, 290.0)
	return maxf(70.0, base_h * float(prof["token_scale"]) * scale_h * _row_scale(tile_idx))


func get_tile_at_local_pos(pos: Vector2) -> int:
	# Character art sits ABOVE the floor, so unit sprites win the hit test before floor tiles.
	var tok_tile: int = _token_hit_tile(pos)
	if tok_tile >= 0:
		return tok_tile
	for i: int in range(GRID_SIZE):
		if Geometry2D.is_point_in_polygon(pos, get_tile_quad(i)):
			return i
	return -1


func _token_hit_tile(pos: Vector2) -> int:
	var best_tile: int = -1
	var best_z: int = -999
	for k: String in _tokens.keys():
		var tok: UnitToken = _tokens[k]
		if not is_instance_valid(tok) or not tok.visible or tok.is_dying():
			continue
		if not tok.get_hit_rect_local().has_point(pos):
			continue
		var z: int = tok.z_index * 100 + (50 if k == _hover_unit_key else 0) + _tile_xy(tok.current_tile).y
		if z > best_z:
			best_z = z
			best_tile = tok.current_tile
	return best_tile


func get_unit_token_count() -> int:
	return _tokens.size()


func get_token_for_tile(tile_idx: int) -> UnitToken:
	var k: String = _token_key_at_tile(tile_idx)
	return _tokens[k] if (k != "" and _tokens.has(k)) else null


func _token_key_at_tile(tile_idx: int) -> String:
	if _state == null or tile_idx < 0 or tile_idx >= GRID_SIZE:
		return ""
	var occ: Dictionary = _state.get_entity_at_tile(tile_idx)
	match str(occ.get("kind", "")):
		"player":
			return "player"
		"enemy":
			return "e_%d" % int(occ.get("uid", -1))
		"obstacle":
			return "o_%d" % int(occ.get("uid", -1))
	return ""


## Global anchor rect for a hover tooltip: the unit art when a unit stands there, else the tile.
func get_tooltip_anchor_rect(tile_idx: int) -> Rect2:
	var tok: UnitToken = get_token_for_tile(tile_idx)
	if tok != null:
		var hr: Rect2 = tok.get_hit_rect_local()
		return Rect2(global_position + hr.position, hr.size)
	var tile_r: Rect2 = get_tile_rect(tile_idx)
	return Rect2(global_position + tile_r.position, tile_r.size)


func get_tooltip_at_tile(tile_idx: int) -> Dictionary:
	if _state == null or tile_idx < 0 or tile_idx >= GRID_SIZE:
		return {}
	var tk: String = _token_key_at_tile(tile_idx)
	if tk != "" and _tokens.has(tk):
		return _tokens[tk].get_tooltip_data(_state)
	var te: Dictionary = _state.tile_effects[tile_idx]
	var tkind: String = str(te.get("kind", ""))
	var xy: Vector2i = _tile_xy(tile_idx)
	if tkind != "":
		var tdef: Dictionary = _state.gd.get_tile(tkind)
		return {
			"title": UiTheme.tile_badge_text(te),
			"color": UiTheme.tile_badge_color(te),
			"body": "%s\n站位 (%d, %d) · %s · 剩 %dT" % [str(tdef.get("desc", "")), xy.x, xy.y, ROW_LABELS[xy.y], int(te.get("turns", 0))],
		}
	return {}


func _weather_shader_idx(wid: String) -> int:
	match wid:
		"heatwave", "solar_storm":
			return 1
		"rich_oxygen":
			return 2
		"gale", "tempest":
			return 3
		"heavy_gravity", "event_horizon":
			return 4
		"cold_snap", "absolute_zero":
			return 5
		"aurora", "prism_aurora":
			return 6
		_:
			return 0


func _zone_lighting(zone: int, wid: String) -> Dictionary:
	var rim: Color = Color(1.0, 0.76, 0.42)
	var rim_dir: float = 1.0
	var bounce: Color = Color(0.85, 0.46, 0.18)
	var ray: Color = Color(1.0, 0.80, 0.46)
	var wind: float = 0.35
	if zone == 2:
		rim = Color(1.0, 0.56, 0.24)
		bounce = Color(1.0, 0.42, 0.12)
		ray = Color(1.0, 0.62, 0.28)
	elif zone == 3:
		rim = Color(0.95, 0.84, 0.56)
		bounce = Color(0.45, 0.50, 0.78)
		ray = Color(1.0, 0.90, 0.62)

	match wid:
		"heatwave", "solar_storm":
			rim = Color(1.0, 0.50, 0.18)
			bounce = Color(1.25, 0.42, 0.12)
			ray = Color(1.25, 0.58, 0.22)
			wind = 0.65
		"gale", "tempest":
			rim = Color(0.56, 0.88, 1.0)
			bounce = Color(0.28, 0.58, 0.82)
			ray = Color(0.62, 0.90, 1.0)
			wind = 2.65
		"heavy_gravity", "event_horizon":
			rim = Color(0.76, 0.52, 1.0)
			bounce = Color(0.42, 0.22, 0.76)
			ray = Color(0.74, 0.48, 1.0)
			wind = 0.20
		"cold_snap", "absolute_zero":
			rim = Color(0.66, 0.88, 1.0)
			bounce = Color(0.32, 0.62, 0.95)
			ray = Color(0.70, 0.90, 1.0)
			wind = 0.85
		"aurora", "prism_aurora":
			rim = Color(0.55, 1.0, 0.86)
			bounce = Color(0.72, 0.36, 0.78)
			ray = Color(0.58, 1.0, 0.86)
			wind = 0.50
		"rich_oxygen":
			rim = Color(0.45, 0.92, 1.0)
			bounce = Color(0.20, 0.68, 0.88)
			ray = Color(0.48, 0.90, 1.0)
			wind = 0.55
	return { "rim": rim, "rim_dir": rim_dir, "bounce": bounce, "ray": ray, "wind": wind }


func sync_from_state(
	state: BattleState,
	is_targeting: bool,
	legal_tiles: Array[int],
	hover_tile: int,
	preview_push_delta: int = 0,
	animate: bool = true
) -> void:
	_state = state
	_is_targeting = is_targeting
	_legal_tiles = legal_tiles.duplicate()
	_hover_tile = hover_tile
	_preview_push_delta = preview_push_delta
	_preview_push_tile = hover_tile if (is_targeting and legal_tiles.has(hover_tile) and preview_push_delta != 0) else -1

	var edef_cur: Dictionary = state.gd.get_encounter(state.encounter_id)
	var zone_num: int = int(roundf(float(edef_cur.get("zone", 1))))
	var wid: String = state.current_weather_id
	var w_idx: int = _weather_shader_idx(wid)
	var lighting: Dictionary = _zone_lighting(zone_num, wid)

	if _bg_rect != null:
		_bg_rect.texture = ArtRegistry.get_backdrop_for_encounter(state.gd, state.encounter_id, state.backdrop_override)
	if _bg_mat != null:
		var w_tint: Color = Color.WHITE
		var w_mix: float = 0.0
		match w_idx:
			1:
				w_tint = Color(1.0, 0.68, 0.48)
				w_mix = 0.30
			2:
				w_tint = Color(0.68, 0.92, 1.0)
				w_mix = 0.22
			3:
				w_tint = Color(0.64, 0.86, 1.0)
				w_mix = 0.28
			4:
				w_tint = Color(0.76, 0.60, 1.0)
				w_mix = 0.30
			5:
				w_tint = Color(0.68, 0.88, 1.0)
				w_mix = 0.30
			6:
				w_tint = Color(0.90, 0.78, 1.0)
				w_mix = 0.22
		_bg_mat.set_shader_parameter("weather_tint", w_tint)
		_bg_mat.set_shader_parameter("weather_mix", w_mix)
		_bg_mat.set_shader_parameter("weather_idx", w_idx)
		_bg_mat.set_shader_parameter("weather_overclock", 1.0 if state.weather_overclock_turns > 0 else 0.0)
		_bg_mat.set_shader_parameter("overdrive_vig", 1.0 if state.in_overdrive else 0.0)
		_bg_mat.set_shader_parameter("zone_idx", zone_num)
		_bg_mat.set_shader_parameter("ray_color", lighting["ray"] as Color)

	_sync_summons(state)
	_ensure_front_layers()

	_danger_dmg_map.clear()
	_hovered_enemy_uid = -1
	_hover_unit_key = _token_key_at_tile(_hover_tile)
	if _hover_tile >= 0 and _hover_tile < GRID_SIZE:
		var h_occ: Dictionary = state.get_entity_at_tile(_hover_tile)
		if str(h_occ.get("kind", "")) == "enemy":
			_hovered_enemy_uid = int(h_occ.get("uid", -1))

	for e: Dictionary in state.get_alive_enemies():
		if bool(e.get("planned_pursuit", false)):
			continue
		var edef: Dictionary = state.gd.get_enemy(str(e.get("enemy_id", "")))
		var acts: Array = edef.get("actions", []) as Array
		if acts.is_empty():
			continue
		var act: Dictionary = acts[int(e.get("action_index", 0)) % acts.size()] as Dictionary
		var dmg: int = int(roundf(float(act.get("damage", 0))))
		if dmg > 0:
			dmg = int(floor(float(dmg * state.enemy_dmg_mult_pct) / 100.0))
			if (e.get("statuses", {}) as Dictionary).has("weaken"):
				dmg = int(floor(float(dmg * 70) / 100.0))
			if state.in_overdrive:
				dmg = int(floor(float(dmg * 200) / 100.0))
			for t: int in GridSystem.compute_enemy_intent_tiles(state, e, act):
				_danger_dmg_map[t] = int(_danger_dmg_map.get(t, 0)) + dmg

	var alive_keys: Dictionary[String, bool] = {}
	var wind_val: float = float(lighting["wind"])
	var rim_col: Color = lighting["rim"] as Color
	var rim_dir: float = float(lighting["rim_dir"])
	var bounce_col: Color = lighting["bounce"] as Color

	var p_key: String = "player"
	alive_keys[p_key] = true
	var p_tok: UnitToken = _get_or_create_token(p_key)
	p_tok.base_z_index = _depth_z(state.player_tile)
	p_tok.z_index = p_tok.base_z_index
	p_tok.set_environment_context(wind_val, rim_col, rim_dir, bounce_col)
	p_tok.sync_player(state)
	var p_rect: Rect2 = _token_rect(state.player_tile, 1, "417")
	if animate and p_tok.visible:
		p_tok.tween_to_rect(p_rect, 0.18)
	else:
		p_tok.position = p_rect.position
		p_tok.size = p_rect.size
		p_tok._layout_children()
	p_tok.visible = true

	for e: Dictionary in state.get_alive_enemies():
		var euid: int = int(e.get("uid", -1))
		var eid: String = str(e.get("enemy_id", ""))
		var ek: String = "e_%d" % euid
		alive_keys[ek] = true
		var etok: UnitToken = _get_or_create_token(ek)
		etok.base_z_index = _depth_z(int(e.get("tile", 0)))
		etok.z_index = etok.base_z_index
		etok.set_environment_context(wind_val, rim_col, -rim_dir, bounce_col)
		etok.sync_enemy(state, e)
		var erect: Rect2 = _token_rect(int(e.get("tile", 0)), int(e.get("size_tiles", 1)), eid)
		if animate:
			etok.tween_to_rect(erect, 0.18)
		else:
			etok.position = erect.position
			etok.size = erect.size
			etok._layout_children()
		etok.visible = true

	for o: Dictionary in state.obstacles:
		if not bool(o.get("alive", false)):
			continue
		var ouid: int = int(o.get("uid", -1))
		var oid: String = str(o.get("obstacle_id", ""))
		var ok: String = "o_%d" % ouid
		alive_keys[ok] = true
		var otok: UnitToken = _get_or_create_token(ok)
		otok.base_z_index = _depth_z(int(o.get("tile", 0)))
		otok.z_index = otok.base_z_index
		otok.set_environment_context(wind_val, rim_col, -rim_dir, bounce_col)
		otok.sync_obstacle(state, o)
		var orect: Rect2 = _token_rect(int(o.get("tile", 0)), 1, oid)
		if animate:
			otok.tween_to_rect(orect, 0.16)
		else:
			otok.position = orect.position
			otok.size = orect.size
			otok._layout_children()
		otok.visible = true

	var dead_keys: Array[String] = []
	for k: String in _tokens.keys():
		if not alive_keys.has(k):
			dead_keys.append(k)
	for dk: String in dead_keys:
		var dt: UnitToken = _tokens[dk]
		_tokens.erase(dk)
		if animate:
			var is_boss_tok: bool = (dt.size_tiles >= 2 or dt.unit_def_id.begins_with("boss_"))
			dt.play_death_pop(is_boss_tok, null)
		else:
			dt.queue_free()

	_apply_hover_occlusion()
	_queue_all_redraws()


func _sync_summons(state: BattleState) -> void:
	if _summon_holder == null:
		return
	for ch: Node in _summon_holder.get_children():
		ch.queue_free()
	var idx: int = 0
	for s: Dictionary in state.summons:
		var sid: String = str(s.get("summon_id", ""))
		var turns: int = int(s.get("turns", 0))
		var card: Control = Control.new()
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.position = Vector2(float(idx) * 90.0, 0.0)
		card.size = Vector2(82.0, 82.0)
		card.draw.connect(func() -> void:
			var sc_col: Color = UiTheme.COL_THERMAL if sid == "ember_furnace" else (UiTheme.COL_GRAVITY if sid == "gravity_beacon" else UiTheme.COL_KINETIC)
			card.draw_circle(Vector2(41.0, 33.0), 34.0, Color(sc_col.r * 1.2, sc_col.g * 1.2, sc_col.b * 1.2, 0.16))
		)
		_summon_holder.add_child(card)

		var icon_rect: TextureRect = TextureRect.new()
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_rect.position = Vector2(5.0, 0.0)
		icon_rect.size = Vector2(72.0, 66.0)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.texture = ArtRegistry.get_unit_texture("summon", sid)
		card.add_child(icon_rect)

		var badge: PanelContainer = PanelContainer.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.position = Vector2(8.0, 62.0)
		badge.size = Vector2(66.0, 18.0)
		badge.add_theme_stylebox_override("panel", UiTheme.make_pill_badge(Color(0.05, 0.07, 0.11, 0.88), UiTheme.COL_GOLD, 4, 1))
		card.add_child(badge)

		var lbl: Label = Label.new()
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.text = "%s %dT" % [UiTheme.summon_cn(sid), turns]
		lbl.add_theme_font_size_override("font_size", 8)
		lbl.add_theme_color_override("font_color", UiTheme.COL_GOLD)
		badge.add_child(lbl)
		idx += 1


func _ensure_front_layers() -> void:
	if _front_fx_overlay == null:
		_front_fx_overlay = Control.new()
		_front_fx_overlay.name = "FrontTerrainFx"
		_front_fx_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_front_fx_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_front_fx_overlay.z_index = Z_GROUND_FX
		_front_fx_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_front_fx_overlay.draw.connect(_draw_front_terrain_fx)
		add_child(_front_fx_overlay)
	if _front_atmo == null:
		_front_atmo = Control.new()
		_front_atmo.name = "FrontAtmosphere"
		_front_atmo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_front_atmo.z_index = Z_FRONT_ATMO
		_front_atmo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_front_atmo.draw.connect(_draw_front_atmosphere)
		add_child(_front_atmo)


func _get_or_create_token(key: String) -> UnitToken:
	if _tokens.has(key):
		return _tokens[key]
	var tok: UnitToken = UnitToken.new()
	add_child(tok)
	_tokens[key] = tok
	return tok


## Depth sort: front rows draw over back rows (z 5..7); acting enemy uses 8; hover NEVER lifts z_index over front units.
func _depth_z(tile_idx: int) -> int:
	return Z_UNIT_BASE + _tile_xy(tile_idx).y


func _token_columns(tok: UnitToken) -> Array[int]:
	var cols: Array[int] = []
	var x0: int = _tile_xy(tok.current_tile).x
	for i: int in range(maxi(1, tok.size_tiles)):
		cols.append(x0 + i)
	return cols


## Hovering a unit strictly preserves z_index = 5 + row (never overlaps front-row units),
## adds golden contour highlight + breathing focus, and fades units IN FRONT of it in the same column.
func _apply_hover_occlusion() -> void:
	var hov: UnitToken = _tokens[_hover_unit_key] if (_hover_unit_key != "" and _tokens.has(_hover_unit_key)) else null
	var hov_cols: Array[int] = []
	if hov != null:
		hov_cols = _token_columns(hov)
	var hov_row: int = _tile_xy(hov.current_tile).y if hov != null else -1
	var active_key: String = "e_%d" % _active_enemy_uid if _active_enemy_uid != -1 else ""
	for k: String in _tokens.keys():
		var tok: UnitToken = _tokens[k]
		if not is_instance_valid(tok) or tok.is_dying():
			continue
		tok.base_z_index = _depth_z(tok.current_tile)
		tok.z_index = Z_UNIT_ACTING if k == active_key else tok.base_z_index
		var fade: bool = false
		if hov != null and tok != hov and _tile_xy(tok.current_tile).y > hov_row:
			for c: int in _token_columns(tok):
				if hov_cols.has(c):
					fade = true
					break
		tok.set_occlusion_fade(OCCLUDER_ALPHA if fade else 1.0)
		tok.set_hover_highlight(tok == hov)
	if hov != null:
		hov.set_occlusion_fade(1.0)


func set_active_enemy_highlight(euid: int, intent_tiles: Array[int], bubble_text: String, is_pursuit: bool = false, move_dest: int = -1) -> void:
	clear_active_enemy_highlight()
	_active_enemy_uid = euid
	_active_enemy_tiles = intent_tiles.duplicate()
	_active_action_bubble = bubble_text
	_active_is_pursuit = is_pursuit
	_active_move_dest = move_dest
	var ek: String = "e_%d" % euid
	if _tokens.has(ek) and is_instance_valid(_tokens[ek]):
		_tokens[ek].set_acting_highlight(true)
	_apply_hover_occlusion()
	_queue_all_redraws()


func clear_active_enemy_highlight() -> void:
	if _active_enemy_uid != -1:
		var ek: String = "e_%d" % _active_enemy_uid
		if _tokens.has(ek) and is_instance_valid(_tokens[ek]):
			_tokens[ek].set_acting_highlight(false)
	_active_enemy_uid = -1
	_active_enemy_tiles.clear()
	_active_action_bubble = ""
	_active_is_pursuit = false
	_active_move_dest = -1
	_apply_hover_occlusion()
	_queue_all_redraws()


func clear_hover_and_effects() -> void:
	_hover_tile = -1
	_hovered_enemy_uid = -1
	_hover_unit_key = ""
	_preview_push_tile = -1
	_preview_push_delta = 0
	_preview_tile_overrides.clear()
	clear_active_enemy_highlight()


func animate_token_move_to_tile(token_key: String, to_tile: int, duration: float = 0.22) -> void:
	if not _tokens.has(token_key) or not is_instance_valid(_tokens[token_key]):
		return
	var tok: UnitToken = _tokens[token_key]
	tok.current_tile = clampi(to_tile, 0, GRID_SIZE - 1)
	var target_r: Rect2 = _token_rect(tok.current_tile, tok.size_tiles, tok.unit_def_id)
	tok.tween_to_rect(target_r, duration)
	_apply_hover_occlusion()
	_queue_all_redraws()


func apply_preview_tile_effect(tile_idx: int, tile_id: String, turns: int) -> void:
	if tile_idx < 0 or tile_idx >= GRID_SIZE or tile_id == "":
		return
	_preview_tile_overrides[tile_idx] = {
		"kind": tile_id,
		"turns": maxi(1, turns),
		"tier": 1,
		"molten_cage": false,
		"cage_bonus_dmg": 0,
	}
	_queue_all_redraws()


func clear_preview_tile_effects() -> void:
	_preview_tile_overrides.clear()
	_queue_all_redraws()


func play_single_visual_event(ev: Dictionary, vfx: VfxLayer, juice: ArenaJuice, sfx: SfxSynth, combo_step: int = 0) -> void:
	_dispatch_single_event(ev, vfx, juice, sfx, combo_step)


func get_hover_unit_key() -> String:
	return _hover_unit_key


func _token_rect(tile_idx: int, sz_tiles: int, def_id: String = "") -> Rect2:
	var t0: int = clampi(tile_idx, 0, GRID_SIZE - 1)
	var t1: int = clampi(tile_idx + sz_tiles - 1, 0, GRID_SIZE - 1)
	if _tile_xy(t1).y != _tile_xy(t0).y:
		t1 = t0
	# Feet stand on the tile centre (2-wide units: midpoint of both tiles); no pedestal under the boots.
	var foot: Vector2 = (get_tile_foot_local(t0) + get_tile_foot_local(t1)) * 0.5
	var q0: PackedVector2Array = get_tile_quad(t0)
	var q1: PackedVector2Array = get_tile_quad(t1)
	var span_w: float = maxf(40.0, q1[2].x - q0[3].x)
	var body_h: float = _body_h_for(t0, def_id)
	var w: float = maxf(span_w * 0.92, body_h * 1.02)
	var tok_h: float = body_h + UnitToken.FOOT_PAD
	var x: float = clampf(foot.x - w * 0.5, 2.0, maxf(2.0, size.x - w - 2.0))
	var y: float = foot.y - body_h
	return Rect2(x, y, w, tok_h)


func play_battle_intro(state: BattleState, vfx: VfxLayer, juice: ArenaJuice, sfx: SfxSynth) -> void:
	if state == null or DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	var edef: Dictionary = state.gd.get_encounter(state.encounter_id)
	var is_boss: bool = (str(edef.get("tier", "")) == "boss")
	var zone_num: int = int(roundf(float(edef.get("zone", 1))))
	var enc_name: String = str(edef.get("name", state.encounter_id))
	var clean_name: String = enc_name.get_slice("·", 1) if (is_boss and enc_name.contains("首领·")) else enc_name
	var wdef: Dictionary = state.gd.get_weather(state.current_weather_id)
	var title: String = ("【区域%d首领】%s" % [zone_num, clean_name]) if is_boss else enc_name
	var subtitle: String = "星象 · %s" % str(wdef.get("name", ""))
	var accent: Color = UiTheme.COL_OVERDRIVE if is_boss else UiTheme.COL_GOLD

	if _bg_rect != null:
		if _intro_bg_tween != null and _intro_bg_tween.is_valid():
			_intro_bg_tween.kill()
		_bg_rect.pivot_offset_ratio = Vector2(0.5, 0.5)
		_bg_rect.scale = Vector2(1.06, 1.06)
		_intro_bg_tween = create_tween()
		_intro_bg_tween.set_ignore_time_scale(true)
		_intro_bg_tween.tween_property(_bg_rect, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	if vfx != null:
		vfx.play_intro_overlay(title, subtitle, accent, is_boss)
	if sfx != null:
		sfx.play("battle_intro_boss" if is_boss else "battle_intro_normal", -5.0 if is_boss else -6.5)

	if _tokens.has("player"):
		_tokens["player"].play_entry_dash(-135.0, false, 0.04, vfx, juice, sfx)

	var e_idx: int = 0
	for k: String in _tokens.keys():
		if k == "player":
			continue
		var tok: UnitToken = _tokens[k]
		if k.begins_with("o_"):
			tok.play_entry_dash(0.0, false, 0.16, vfx, juice, sfx)
		else:
			var drop_boss: bool = (tok.size_tiles >= 2 or tok.unit_def_id.begins_with("boss_"))
			tok.play_entry_dash(105.0, drop_boss, 0.12 + float(e_idx) * 0.08, vfx, juice, sfx)
			e_idx += 1


func play_visual_events(events: Array[Dictionary], vfx: VfxLayer, juice: ArenaJuice, sfx: SfxSynth) -> void:
	if events.is_empty():
		return
	_combo_step = 0
	var is_headless: bool = (DisplayServer.get_name() == "headless" or not is_inside_tree())
	var beat: int = 0
	for ev: Dictionary in events:
		var ev_copy: Dictionary = ev.duplicate(true)
		var step_snap: int = _combo_step
		if is_headless or beat == 0:
			_dispatch_single_event(ev_copy, vfx, juice, sfx, step_snap)
		else:
			var delay: float = minf(0.46, float(beat) * 0.072)
			var timer: SceneTreeTimer = get_tree().create_timer(delay, true, false, true)
			timer.timeout.connect(func() -> void:
				if is_instance_valid(self) and is_instance_valid(vfx) and is_instance_valid(juice) and is_instance_valid(sfx):
					_dispatch_single_event(ev_copy, vfx, juice, sfx, step_snap)
			)
		var t: String = str(ev.get("type", ""))
		if t in ["damage", "collision", "barrel_explode", "reaction", "overdrive", "enemy_attack", "shift", "dodge", "enemy_dead"]:
			beat += 1
		if t in ["damage", "collision", "barrel_explode", "reaction", "enemy_dead"]:
			_combo_step += 1


func _dispatch_single_event(ev: Dictionary, vfx: VfxLayer, juice: ArenaJuice, sfx: SfxSynth, combo_step: int = 0) -> void:
	var t: String = str(ev.get("type", ""))
	if t == "shift":
		var to_el: String = str(ev.get("to", "kinetic"))
		var ppos: Vector2 = get_tile_center_global(int(ev.get("tile", 1)))
		var col: Color = UiTheme.element_color(to_el)
		vfx.spawn_ring(ppos, 130.0, col, 0.36)
		vfx.spawn_burst(ppos, 24, col, 290.0)
		vfx.show_phase_banner("相变 · %s" % UiTheme.element_cn(to_el), col)
		sfx.play("shift_%s" % to_el if to_el in ["kinetic", "thermal", "gravity"] else "shift", -7.0)
		juice.add_trauma(0.22)
	elif t == "dodge":
		var dg_pos: Vector2 = get_tile_center_global(int(ev.get("tile", 1)))
		vfx.spawn_number(dg_pos + Vector2(0, -18), "闪避!", UiTheme.COL_KINETIC, 1.08)
		vfx.spawn_ring(dg_pos, 72.0, UiTheme.COL_KINETIC, 0.24)
		if _tokens.has("player"):
			_tokens["player"].play_dodge_evade()
		sfx.play("dodge_blink", -7.5)
	elif t == "move":
		var f_pos: Vector2 = get_tile_floor_global(int(ev.get("from_tile", 0)))
		var to_t: int = int(ev.get("to_tile", 0))
		var t_pos: Vector2 = get_tile_floor_global(to_t)
		var dir_x: float = signf(t_pos.x - f_pos.x)
		vfx.spawn_dust_puff(f_pos - Vector2(0.0, 4.0), dir_x, 7)
		vfx.spawn_dust_puff(t_pos - Vector2(0.0, 4.0), -dir_x, 5)
	elif t == "tile_place":
		var tp_pos: Vector2 = get_tile_floor_global(int(ev.get("tile", 0))) - Vector2(0.0, 4.0)
		var tid: String = str(ev.get("tile_id", ""))
		var tc: Color = UiTheme.COL_THERMAL if (tid == "fire" or tid == "lava") else (UiTheme.COL_GRAVITY if tid.contains("well") else UiTheme.COL_KINETIC)
		vfx.spawn_ring(tp_pos, 96.0 if bool(ev.get("upgraded", false)) else 70.0, tc, 0.30)
		vfx.spawn_burst(tp_pos, 12, tc, 210.0, Vector2.UP)
	elif t == "damage":
		var dmg: int = int(ev.get("amount", 0))
		var sh: int = int(ev.get("shield_absorbed", 0))
		var sh_broken: bool = bool(ev.get("shield_broken", false))
		var is_player: bool = (str(ev.get("kind", "")) == "player")
		var tile_i: int = int(ev.get("tile", 0))
		var dpos: Vector2 = get_tile_center_global(tile_i)
		var elem_s: String = str(ev.get("element", ""))
		var is_weak: bool = bool(ev.get("weak", false))
		var heavy: bool = (dmg >= 900 or is_weak or sh_broken)
		var col: Color = UiTheme.COL_DANGER if is_player else (UiTheme.COL_GOLD if is_weak else UiTheme.element_color(elem_s))
		var tk: String = "player" if is_player else "e_%d" % int(ev.get("uid", -1))

		if is_player:
			if sh > 0:
				vfx.spawn_shield_ripple(dpos, sh_broken)
				if _tokens.has("player"):
					if sh_broken:
						_tokens["player"].play_shield_break()
					else:
						_tokens["player"].play_shield_block()
				if sh_broken:
					vfx.spawn_number(dpos + Vector2(0, -48), "破盾!", Color("#7DD3FC"), 1.30)
					sfx.play("shield_break", -4.5)
				else:
					sfx.play("shield_block", -7.0)
			if dmg > 0:
				vfx.spawn_player_hurt_vignette(heavy, juice.reduce_flash)
				vfx.spawn_number(dpos, "-%d" % dmg, UiTheme.COL_DANGER, 1.34 if heavy else 1.08)
				vfx.spawn_burst(dpos, 22 if heavy else 12, UiTheme.COL_DANGER, 320.0, Vector2(-1.0, -0.35))
				if _tokens.has("player"):
					_tokens["player"].play_hit_react(heavy, Color(1.85, 0.36, 0.28), -1.0)
				juice.add_kick(Vector2(-15.0 if heavy else -8.0, 4.0))
				juice.add_trauma(0.55 if heavy else 0.28)
				if heavy:
					juice.hit_stop(0.055, 0.12)
				sfx.play("player_hurt", -4.5 if heavy else -7.0)
			elif sh > 0 and not sh_broken:
				vfx.spawn_number(dpos, "格挡 -%d" % sh, Color("#7DD3FC"), 0.94)
			return

		if sh > 0:
			vfx.spawn_shield_ripple(dpos, sh_broken)
			if _tokens.has(tk):
				if sh_broken:
					_tokens[tk].play_shield_break()
				else:
					_tokens[tk].play_shield_block()
			if sh_broken:
				vfx.spawn_number(dpos + Vector2(0, -52), "破盾!", Color("#93C5FD"), 1.34)
				sfx.play("shield_break", -4.5)
			elif dmg == 0:
				vfx.spawn_number(dpos, "格挡 -%d" % sh, Color("#7DD3FC"), 0.94)
				sfx.play("shield_block", -7.5)

		if _state != null:
			var hero_p: Vector2 = get_tile_center_global(_state.player_tile)
			if elem_s == "kinetic":
				vfx.spawn_kinetic_pierce(hero_p, dpos, heavy)
			elif elem_s == "thermal":
				vfx.spawn_thermal_blast(hero_p, dpos, heavy)
			elif elem_s == "gravity":
				vfx.spawn_gravity_implosion(dpos, 118.0 if heavy else 88.0, heavy)
			else:
				vfx.spawn_beam(hero_p, dpos, col, 0.20)
				vfx.spawn_slash(dpos, _rng.randf_range(-0.55, 0.55), 104.0 if heavy else 76.0, col, heavy)
			if _tokens.has("player"):
				_tokens["player"].play_lunge(1.0, vfx)

		if is_weak:
			vfx.spawn_cross_slash(dpos, 118.0, Color(1.98, 1.44, 0.36))
			vfx.spawn_crit_lines(dpos, 134.0, UiTheme.COL_GOLD)
			vfx.spawn_slash(dpos, 0.72, 112.0, Color(1.95, 1.35, 0.35), true)
			juice.punch_zoom(0.032, 0.22)

		if dmg > 0:
			vfx.spawn_number(dpos, "-%d%s" % [dmg, " 弱点!" if is_weak else ""], col, 1.44 if is_weak else (1.28 if heavy else 1.06))
			vfx.spawn_burst(dpos, 30 if heavy else 16, col, 380.0 if heavy else 260.0, Vector2(1.0, -0.35))
			vfx.spawn_dust_puff(get_tile_floor_global(tile_i) - Vector2(0.0, 4.0), 1.0, 6 if heavy else 3)

		if _tokens.has(tk):
			var flash_c: Color = Color(2.0, 1.65, 0.65) if is_weak else Color(1.65, 1.52, 1.30)
			_tokens[tk].play_hit_react(heavy, flash_c, 1.0)

		juice.add_kick(Vector2(12.0 if heavy else 6.0, 2.0))
		if is_weak:
			juice.add_trauma(0.58)
			juice.hit_stop(0.068, 0.08)
			sfx.play_combo("hit_weak_crit", combo_step, -4.5)
		elif sh_broken:
			juice.add_trauma(0.52)
			juice.hit_stop(0.055, 0.10)
		elif heavy:
			juice.add_trauma(0.46)
			juice.hit_stop(0.048, 0.10)
			var h_key: String = "hit_%s" % elem_s if elem_s in ["kinetic", "thermal", "gravity"] else "heavy_hit"
			sfx.play_combo(h_key, combo_step, -5.5)
		else:
			juice.add_trauma(0.20)
			var n_key: String = "hit_%s" % elem_s if elem_s in ["kinetic", "thermal", "gravity"] else "hit"
			sfx.play_combo(n_key, combo_step, -7.5)
	elif t == "shield":
		var spos: Vector2 = get_tile_center_global(int(ev.get("tile", 1)))
		vfx.spawn_ring(spos, 84.0, Color("#68B5E8"), 0.30)
		vfx.spawn_number(spos + Vector2(0, -18), "+盾 %d" % int(ev.get("amount", 0)), Color("#7DD3FC"), 0.96)
		sfx.play("shield", -8.0)
	elif t == "collision":
		var cpos: Vector2 = get_tile_center_global(int(ev.get("tile", 0)))
		vfx.spawn_ring(cpos, 114.0, UiTheme.COL_KINETIC, 0.34)
		vfx.spawn_slash(cpos, 0.0, 92.0, Color("#E0F2FE"), true)
		vfx.spawn_burst(cpos, 28, Color("#E0F2FE"), 410.0)
		vfx.spawn_dust_puff(get_tile_floor_global(int(ev.get("tile", 0))) - Vector2(0.0, 4.0), 0.0, 9)
		vfx.spawn_number(cpos + Vector2(0, -24), "撞击 %d!" % int(ev.get("amount", 0)), UiTheme.COL_KINETIC, 1.28)
		juice.add_trauma(0.54)
		juice.punch_zoom(0.024, 0.18)
		juice.hit_stop(0.048, 0.12)
		sfx.play_combo("collision", combo_step, -5.5)
	elif t == "barrel_explode":
		var bpos: Vector2 = get_tile_center_global(int(ev.get("tile", 0)))
		vfx.spawn_ring(bpos, 178.0, Color("#FB923C"), 0.48)
		vfx.spawn_impact_flash(bpos, 120.0, Color("#FF7A3D"), 0.24)
		vfx.spawn_burst(bpos, 42, UiTheme.COL_THERMAL, 460.0)
		vfx.spawn_dust_puff(get_tile_floor_global(int(ev.get("tile", 0))) - Vector2(0.0, 4.0), 0.0, 12)
		vfx.spawn_number(bpos, "爆炸!", UiTheme.COL_GOLD, 1.52)
		juice.add_trauma(0.78)
		juice.punch_zoom(0.036, 0.26)
		juice.hit_stop(0.064, 0.08)
		sfx.play("explosion", -3.5)
	elif t == "reaction":
		var rpos: Vector2 = get_tile_center_global(int(ev.get("tile", 0)))
		var rid: String = str(ev.get("id", ""))
		var rtxt: String = "爆燃!" if rid == "deflagration" else ("熔核囚笼!" if rid == "molten_cage" else ("超重弹珠!" if rid == "heavy_pinball" else ("引力聚拢!" if rid == "gravity_gather" else "火势助推!")))
		var rcol: Color = UiTheme.COL_GRAVITY if (rid == "heavy_pinball" or rid == "gravity_gather") else UiTheme.COL_THERMAL
		vfx.spawn_ring(rpos, 152.0, rcol, 0.44)
		vfx.spawn_impact_flash(rpos, 102.0, rcol, 0.20)
		vfx.spawn_burst(rpos, 34, rcol, 400.0)
		vfx.spawn_number(rpos + Vector2(0, -22), rtxt, UiTheme.COL_GOLD, 1.40)
		juice.add_trauma(0.60)
		juice.punch_zoom(0.028, 0.22)
		juice.hit_stop(0.052, 0.12)
		sfx.play("explosion", -5.0)
	elif t == "overdrive":
		var opos: Vector2 = get_tile_center_global(int(ev.get("tile", 1)))
		vfx.spawn_ring(opos, 270.0, UiTheme.COL_OVERDRIVE, 0.56)
		vfx.spawn_ring(opos, 185.0, UiTheme.COL_GOLD, 0.46)
		vfx.spawn_burst(opos, 42, UiTheme.COL_OVERDRIVE, 470.0)
		vfx.show_phase_banner("失控狂暴！全伤 ×2 · 全牌 -1 费", UiTheme.COL_OVERDRIVE)
		juice.add_trauma(0.92)
		juice.punch_zoom(0.042, 0.30)
		juice.hit_stop(0.08, 0.06)
		sfx.play("overdrive", -3.0)
	elif t == "weather_overclock":
		vfx.show_phase_banner("星象超频！", UiTheme.COL_GOLD)
		sfx.play("shift", -4.0)
	elif t == "enemy_dead":
		var d_pos: Vector2 = get_tile_center_global(int(ev.get("tile", 0)))
		var ek_d: String = "e_%d" % int(ev.get("uid", -1))
		var is_b: bool = false
		if _tokens.has(ek_d):
			is_b = (_tokens[ek_d].size_tiles >= 2 or _tokens[ek_d].unit_def_id.begins_with("boss_"))
			_tokens[ek_d].play_death_pop(is_b, vfx)
			_tokens.erase(ek_d)
		else:
			vfx.spawn_death_shatter(d_pos, UiTheme.COL_DANGER, false)
		juice.punch_zoom(0.032 if is_b else 0.018, 0.24)
		sfx.play("explosion", -5.0 if is_b else -6.5, 0.85 if is_b else 1.12)
	elif t == "enemy_attack":
		var ek: String = "e_%d" % int(ev.get("uid", -1))
		sfx.play("enemy_windup", -7.5)
		if _tokens.has(ek):
			_tokens[ek].play_windup_telegraph(-1.0, vfx)
		var from_p: Vector2 = get_tile_center_global(int(ev.get("from_tile", 3)))
		for tg_var: Variant in (ev.get("tiles", []) as Array):
			vfx.spawn_beam(from_p, get_tile_center_global(int(tg_var)), UiTheme.COL_DANGER, 0.20)
		if bool(ev.get("dodged", false)) and not bool(ev.get("evaded_by_dodge", false)):
			var p_tile_ev: int = int(ev.get("player_tile", _state.player_tile if _state != null else 7))
			var miss_pos: Vector2 = get_tile_center_global(p_tile_ev)
			vfx.spawn_number(miss_pos + Vector2(0.0, -24.0), "落空 / 闪避", UiTheme.COL_KINETIC, 1.02)
	elif t == "enemy_move":
		var e_mv_key: String = "e_%d" % int(ev.get("uid", -1))
		var from_t_mv: int = int(ev.get("from_tile", 0))
		var to_t_mv: int = int(ev.get("to_tile", from_t_mv))
		animate_token_move_to_tile(e_mv_key, to_t_mv, 0.22)
		var f_pos_mv: Vector2 = get_tile_floor_global(from_t_mv)
		var t_pos_mv: Vector2 = get_tile_floor_global(to_t_mv)
		var dir_x_mv: float = signf(t_pos_mv.x - f_pos_mv.x)
		vfx.spawn_dust_puff(f_pos_mv - Vector2(0.0, 4.0), dir_x_mv, 7)
		vfx.spawn_dust_puff(t_pos_mv - Vector2(0.0, 4.0), -dir_x_mv, 6)
	elif t == "enemy_shield":
		var e_sh_uid: int = int(ev.get("uid", -1))
		var e_sh_key: String = "e_%d" % e_sh_uid
		var sh_pos: Vector2 = get_tile_center_global(int(ev.get("tile", 3)))
		var sh_amt: int = int(ev.get("amount", 0))
		vfx.spawn_ring(sh_pos, 84.0, Color("#68B5E8"), 0.30)
		vfx.spawn_number(sh_pos + Vector2(0.0, -22.0), "+盾 %d" % sh_amt, Color("#7DD3FC"), 0.96)
		if _tokens.has(e_sh_key) and is_instance_valid(_tokens[e_sh_key]):
			_tokens[e_sh_key].set_shield_preview(int(ev.get("enemy_shield", sh_amt)))
		sfx.play("shield", -8.0)
	elif t == "tile_placed":
		var tp_t: int = int(ev.get("tile", 0))
		var tp_id: String = str(ev.get("tile_id", ""))
		var tp_turns: int = int(ev.get("turns", 2))
		apply_preview_tile_effect(tp_t, tp_id, tp_turns)
		var tp_pos2: Vector2 = get_tile_floor_global(tp_t) - Vector2(0.0, 4.0)
		var tc2: Color = UiTheme.COL_THERMAL if (tp_id == "fire" or tp_id == "lava") else (Color("#7C6EF8") if tp_id == "emp_field" else (UiTheme.COL_GRAVITY if tp_id.contains("well") else UiTheme.COL_KINETIC))
		vfx.spawn_ring(tp_pos2, 74.0, tc2, 0.28)
		vfx.spawn_burst(tp_pos2, 12, tc2, 210.0, Vector2.UP)
	elif t == "emp_debuff":
		var ep_pos: Vector2 = get_tile_center_global(int(ev.get("tile", 7)))
		vfx.spawn_ring(ep_pos, 90.0, Color("#7C6EF8"), 0.34)
		vfx.spawn_number(ep_pos + Vector2(0.0, -24.0), "干扰 EP-%d · 易伤+20%%" % int(ev.get("ep_penalty", 1)), Color("#C4B5FD"), 1.06)
	elif t == "forward_bonus":
		var fb_pos: Vector2 = get_tile_center_global(int(ev.get("tile", 7)))
		vfx.spawn_ring(fb_pos, 86.0, UiTheme.COL_GOLD, 0.30)
		vfx.spawn_number(fb_pos + Vector2(0.0, -24.0), "前压 +%d%% 伤!" % int(ev.get("pct", 25)), UiTheme.COL_GOLD, 1.08)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var idx: int = get_tile_at_local_pos(mm.position)
		if idx != _hover_tile:
			set_hover_tile(idx)
			tile_hovered.emit(idx)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var idx: int = get_tile_at_local_pos(mb.position)
			if idx >= 0:
				tile_clicked.emit(idx)
				accept_event()


func set_hover_tile(idx: int) -> void:
	_hover_tile = idx
	_hover_unit_key = _token_key_at_tile(idx)
	_apply_hover_occlusion()
	_queue_all_redraws()


func _queue_all_redraws() -> void:
	if _back_atmo != null:
		_back_atmo.queue_redraw()
	if _stage_overlay != null:
		_stage_overlay.queue_redraw()
	if _front_fx_overlay != null:
		_front_fx_overlay.queue_redraw()
	if _front_atmo != null:
		_front_atmo.queue_redraw()


func _step_particles(arr: Array[Dictionary], delta: float, wid: String) -> void:
	for p: Dictionary in arr:
		var ny: float = float(p["y"])
		var nx: float = float(p["x"])
		var spd: float = float(p["spd"])
		if wid == "gale" or wid == "tempest":
			nx += spd * 4.2 * delta
			ny += sin(_anim_t * 2.5 + float(p["ph"])) * 0.04 * delta
			if nx > 1.05:
				nx -= 1.10
		elif wid == "heatwave" or wid == "solar_storm" or wid == "rich_oxygen":
			ny -= spd * 1.45 * delta
			nx += sin(_anim_t * 2.2 + float(p["ph"])) * 0.03 * delta
			if ny < -0.04:
				ny += 1.04
		elif wid == "heavy_gravity" or wid == "event_horizon":
			ny += spd * 1.8 * delta
			if ny > 1.04:
				ny -= 1.08
		elif wid == "cold_snap" or wid == "absolute_zero":
			ny += spd * 0.72 * delta
			nx += sin(_anim_t * 1.6 + float(p["ph"])) * 0.045 * delta
			if ny > 1.04:
				ny -= 1.08
		else:
			ny += spd * 0.28 * delta
			nx += sin(_anim_t * 0.9 + float(p["ph"])) * 0.015 * delta
			if ny > 1.04:
				ny -= 1.08
		p["x"] = nx
		p["y"] = ny


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_anim_t += delta
	if _bg_mat != null:
		_bg_mat.set_shader_parameter("camera_breath", Vector2(sin(_anim_t * 0.35), cos(_anim_t * 0.27)))
	if _summon_holder != null:
		var s_idx: int = 0
		for ch: Node in _summon_holder.get_children():
			if ch is Control:
				var c: Control = ch as Control
				c.position = Vector2(float(s_idx) * 90.0 + cos(_anim_t * 1.4 + float(s_idx)) * 4.0, sin(_anim_t * 2.6 + float(s_idx) * 1.8) * 6.0)
			s_idx += 1
	var wid: String = _state.current_weather_id if _state != null else "calm"
	_step_particles(_back_particles, delta, wid)
	_step_particles(_front_particles, delta, wid)
	_queue_all_redraws()


func _draw_weather_particles(canvas: Control, arr: Array[Dictionary], is_front: bool) -> void:
	var w: float = size.x
	var h: float = size.y
	var wid: String = _state.current_weather_id if _state != null else "calm"
	var a_scale: float = 0.72 if is_front else 0.45
	for p: Dictionary in arr:
		var px: float = float(p["x"]) * w
		var py: float = float(p["y"]) * (h - 40.0)
		var sz: float = float(p["sz"])
		var ph: float = float(p["ph"])
		var k: int = int(p["kind"])
		match wid:
			"heatwave", "solar_storm":
				var c_em: Color = Color(1.75, 0.56, 0.14, a_scale) if k != 0 else Color(1.95, 1.05, 0.26, a_scale * 0.9)
				var tail: Vector2 = Vector2(sin(_anim_t * 3.0 + ph) * 6.0, sz * 3.4)
				canvas.draw_line(Vector2(px, py), Vector2(px, py) + tail, c_em, maxf(1.2, sz * 0.65), true)
				canvas.draw_circle(Vector2(px, py), sz * 0.52, Color(2.0, 1.6, 0.85, a_scale))
			"gale", "tempest":
				if k == 0:
					var streak: float = 54.0 + sz * 14.0
					canvas.draw_line(Vector2(px - streak, py), Vector2(px, py - 4.0), Color(0.75, 1.25, 1.65, a_scale * 0.52), 1.6 if is_front else 1.2, true)
				else:
					canvas.draw_line(Vector2(px - 26.0, py), Vector2(px, py - 2.0), Color(1.45, 1.15, 0.65, a_scale * 0.75), 1.8, true)
			"heavy_gravity", "event_horizon":
				if k == 0 and is_front:
					# Levitating dark metallic debris shard shuddering in mid-air
					var dy: float = sin(_anim_t * 4.5 + ph) * 4.0
					var dc: Vector2 = Vector2(px, clampf(py, 90.0, h - 250.0) + dy)
					canvas.draw_colored_polygon(PackedVector2Array([
						dc + Vector2(-sz, -sz * 0.6), dc + Vector2(sz * 1.1, -sz * 0.2), dc + Vector2(sz * 0.3, sz),
					]), Color(0.16, 0.12, 0.22, 0.78))
					canvas.draw_circle(dc, sz * 0.8, Color(1.1, 0.58, 1.7, 0.18))
				else:
					canvas.draw_line(Vector2(px, py - 22.0), Vector2(px, py), Color(1.15, 0.62, 1.75, a_scale * 0.62), 1.8, true)
			"rich_oxygen":
				canvas.draw_circle(Vector2(px, py), sz * 1.2, Color(0.32, 0.92, 1.25, a_scale * 0.28))
				canvas.draw_arc(Vector2(px, py), sz * 1.2, 0.0, TAU, 10, Color(0.62, 1.35, 1.65, a_scale * 0.68), 1.2, true)
			"cold_snap", "absolute_zero":
				var c_ice: Color = Color(0.85, 1.18, 1.45, a_scale * 0.85)
				canvas.draw_circle(Vector2(px, py), sz * 0.75, c_ice)
				if is_front and k == 0:
					canvas.draw_line(Vector2(px - sz, py), Vector2(px + sz, py), c_ice, 1.1)
					canvas.draw_line(Vector2(px, py - sz), Vector2(px, py + sz), c_ice, 1.1)
			"aurora", "prism_aurora":
				var ca: Color = Color(0.45, 1.55, 1.15, a_scale * 0.8) if k == 0 else (Color(1.55, 0.52, 1.35, a_scale * 0.75) if k == 1 else Color(1.65, 1.32, 0.55, a_scale * 0.70))
				canvas.draw_circle(Vector2(px, py), sz * 0.72, ca)
			_:
				# Calm golden foundry dust motes + occasional soft distant steam puff
				var glow: float = 0.5 + 0.5 * sin(_anim_t * 2.0 + ph)
				canvas.draw_circle(Vector2(px, py), sz * 0.68, Color(1.0, 0.82, 0.52, a_scale * 0.42 * glow))


func _draw_back_atmosphere() -> void:
	if _back_atmo == null:
		return
	_draw_weather_particles(_back_atmo, _back_particles, false)


func _draw_front_atmosphere() -> void:
	if _front_atmo == null:
		return
	_draw_weather_particles(_front_atmo, _front_particles, true)


func _draw_stage_overlay() -> void:
	if _stage_overlay == null:
		return
	var w: float = size.x
	var h: float = size.y
	var oc_active: bool = (_state != null and _state.weather_overclock_turns > 0)

	# Seamless multi-stop atmospheric gradient softening floor into bottom dock (NO hard box bar!)
	var grad_steps: int = 10
	var g_top: float = h - 252.0
	var g_h: float = 252.0 / float(grad_steps)
	for gi: int in range(grad_steps):
		var u: float = float(gi + 1) / float(grad_steps)
		var alpha: float = u * u * 0.66
		_stage_overlay.draw_rect(Rect2(0.0, g_top + float(gi) * g_h, w, g_h + 1.0), Color(0.02, 0.03, 0.06, alpha))

	if oc_active:
		var pulse_oc: float = 0.55 + 0.45 * sin(_anim_t * 4.5)
		var corners: Array[Vector2] = _grid_corners()
		_stage_overlay.draw_polyline(PackedVector2Array([corners[0], corners[1], corners[3], corners[2], corners[0]]), Color(1.35, 0.88, 0.24, 0.40 * pulse_oc), 2.5, true)

	var font: Font = theme.default_font if (theme != null and theme.default_font != null) else UiTheme.get_ui_font()

	# Perspective floor tiles: whisper-thin brass seams on the painted steel plates, danger / legal fills.
	for i: int in range(GRID_SIZE):
		var q: PackedVector2Array = get_tile_quad(i)
		var outline: PackedVector2Array = PackedVector2Array([q[0], q[1], q[2], q[3], q[0]])
		var is_danger: bool = _danger_dmg_map.has(i)
		var is_legal: bool = (_is_targeting and _legal_tiles.has(i))
		var is_hover: bool = (i == _hover_tile)
		var enemy_side: bool = (i % GRID_W) >= 3

		if is_danger:
			var dp: float = 0.68 + 0.32 * sin(_anim_t * 6.0)
			_stage_overlay.draw_colored_polygon(q, Color(0.75, 0.12, 0.14, 0.34 * dp))
			_stage_overlay.draw_polyline(outline, Color(1.45, 0.32, 0.28, 0.85 * dp), 2.0, true)
			# Diagonal animated danger hatching clipped to the tile quad
			for s_idx: int in range(5):
				var t0: float = fmod(float(s_idx) / 5.0 + _anim_t * 0.08, 1.0)
				var a: Vector2 = q[3].lerp(q[2], t0)
				var b: Vector2 = q[0].lerp(q[1], clampf(t0 + 0.12, 0.0, 1.0))
				_stage_overlay.draw_line(a, b, Color(1.45, 0.42, 0.32, 0.32 * dp), 1.6)
			if font != null:
				# Danger damage pill strictly locked to TOP-RIGHT corner of tile (clear of unit feet & bottom-left terrain badge!)
				var dp_w: float = 48.0
				var dp_h: float = 15.0
				var dp_x: float = clampf(q[1].x - dp_w - 3.0, q[0].x + 2.0, q[1].x - dp_w)
				var dp_y: float = q[1].y + 2.0
				var dp_r: Rect2 = Rect2(dp_x, dp_y, dp_w, dp_h)
				var dp_sb: StyleBoxFlat = UiTheme.make_box(Color(0.18, 0.03, 0.05, 0.90), Color(0.98, 0.34, 0.30, 0.92), 1, 4, 0, 0)
				_stage_overlay.draw_style_box(dp_sb, dp_r)
				_stage_overlay.draw_string(font, Vector2(dp_r.position.x, dp_r.position.y + 11.0), "危 %d" % int(_danger_dmg_map[i]), HORIZONTAL_ALIGNMENT_CENTER, dp_r.size.x, 9, Color("#FEF2F2"))
		elif is_legal:
			var lp: float = 0.72 + 0.28 * sin(_anim_t * 5.2)
			var lcol: Color = Color(1.35, 0.96, 0.28, 0.96) if is_hover else Color(0.28, 1.38, 0.86, 0.86 * lp)
			_stage_overlay.draw_colored_polygon(q, Color(0.10, 0.42, 0.28, 0.40 if is_hover else 0.24))
			_stage_overlay.draw_polyline(outline, lcol, 2.6, true)
			# Breathing corner reticle ticks on the near edge
			var tick: float = 0.18
			_stage_overlay.draw_line(q[3], q[3].lerp(q[2], tick), lcol, 3.0)
			_stage_overlay.draw_line(q[3], q[3].lerp(q[0], tick * 2.0), lcol, 3.0)
			_stage_overlay.draw_line(q[2], q[2].lerp(q[3], tick), lcol, 3.0)
			_stage_overlay.draw_line(q[2], q[2].lerp(q[1], tick * 2.0), lcol, 3.0)
		else:
			# Idle: delicate seams only, faint side tint so both 3x3 halves read at a glance
			var side_tint: Color = Color(0.30, 0.55, 0.95, 0.05) if not enemy_side else Color(0.95, 0.35, 0.30, 0.05)
			_stage_overlay.draw_colored_polygon(q, side_tint)
			if is_hover:
				_stage_overlay.draw_colored_polygon(q, Color(1.0, 0.86, 0.50, 0.10))
			_stage_overlay.draw_polyline(outline, Color(0.86, 0.70, 0.44, 0.26 if not is_hover else 0.70), 1.0 if not is_hover else 1.8, true)

	# Brass centre seam between the two 3x3 halves
	_stage_overlay.draw_line(grid_point(0.5, 0.0), grid_point(0.5, 1.0), Color(0.95, 0.76, 0.42, 0.42), 2.0, true)

	# Row labels: 后排 / 中排 / 前排 at the left edge of each row
	if font != null:
		var vb: Array[float] = _row_bounds()
		for ry: int in range(GRID_H):
			var lp_pt: Vector2 = grid_point(0.0, (vb[ry] + vb[ry + 1]) * 0.5)
			var lw: float = 34.0
			var lx: float = lp_pt.x - lw - 6.0
			if lx < 4.0:
				lx = lp_pt.x + 4.0
			var lr: Rect2 = Rect2(lx, lp_pt.y - 8.0, lw, 16.0)
			_stage_overlay.draw_rect(lr, Color(0.04, 0.05, 0.08, 0.80))
			_stage_overlay.draw_rect(lr, Color(0.82, 0.64, 0.38, 0.70), false, 1.0)
			_stage_overlay.draw_string(font, Vector2(lr.position.x, lr.position.y + 12.0), ROW_LABELS[ry], HORIZONTAL_ALIGNMENT_CENTER, lw, 10, Color(0.98, 0.88, 0.68, 0.95))


func _draw_front_terrain_fx() -> void:
	if _front_fx_overlay == null:
		return
	var font: Font = theme.default_font if (theme != null and theme.default_font != null) else UiTheme.get_ui_font()
	if _state != null:
		for i: int in range(GRID_SIZE):
			var te: Dictionary = _preview_tile_overrides[i] if _preview_tile_overrides.has(i) else (_state.tile_effects[i] if i < _state.tile_effects.size() else {})
			if str(te.get("kind", "")) == "":
				continue
			_draw_ground_fx_on(_front_fx_overlay, i, te, font)

	# Active enemy spotlight telegraph & action bubble during sequential enemy turn playback
	if _active_enemy_uid != -1:
		var pulse_act: float = 0.65 + 0.35 * sin(_anim_t * 10.0)
		for at_tile: int in _active_enemy_tiles:
			if at_tile >= 0 and at_tile < GRID_SIZE:
				var aq: PackedVector2Array = get_tile_quad(at_tile)
				var aout: PackedVector2Array = PackedVector2Array([aq[0], aq[1], aq[2], aq[3], aq[0]])
				_front_fx_overlay.draw_colored_polygon(aq, Color(1.0, 0.20, 0.16, 0.26 * pulse_act))
				_front_fx_overlay.draw_polyline(aout, Color(1.65, 0.42, 0.28, 0.95 * pulse_act), 3.0, true)
		var act_tok_key: String = "e_%d" % _active_enemy_uid
		if _tokens.has(act_tok_key) and is_instance_valid(_tokens[act_tok_key]):
			var act_tok: UnitToken = _tokens[act_tok_key]
			if _active_is_pursuit and _active_move_dest >= 0 and _active_move_dest < GRID_SIZE:
				var p_from: Vector2 = get_tile_foot_local(act_tok.current_tile) - Vector2(0.0, 12.0)
				var p_to: Vector2 = get_tile_foot_local(_active_move_dest) - Vector2(0.0, 12.0)
				_front_fx_overlay.draw_line(p_from, p_to, Color(1.55, 0.78, 0.24, 0.92), 4.0, true)
				var p_dir: Vector2 = (p_to - p_from).normalized()
				if p_dir.length() > 0.1:
					var p_perp: Vector2 = Vector2(-p_dir.y, p_dir.x)
					_front_fx_overlay.draw_colored_polygon(PackedVector2Array([p_to, p_to - p_dir * 14.0 + p_perp * 8.0, p_to - p_dir * 14.0 - p_perp * 8.0]), Color("#FDE68A"))
			if _active_action_bubble != "" and font != null:
				var hr_act: Rect2 = act_tok.get_hit_rect_local()
				var b_sz: Vector2 = font.get_string_size(_active_action_bubble, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
				var bw: float = clampf(b_sz.x + 22.0, 110.0, 260.0)
				var bh: float = 24.0
				var bx: float = clampf(hr_act.get_center().x - bw * 0.5, 8.0, maxf(8.0, size.x - bw - 8.0))
				var by: float = maxf(172.0, hr_act.position.y - bh - 8.0)
				var br: Rect2 = Rect2(bx, by, bw, bh)
				var b_accent: Color = UiTheme.COL_GOLD if _active_is_pursuit else UiTheme.COL_DANGER
				_front_fx_overlay.draw_rect(br, Color(0.05, 0.06, 0.10, 0.92))
				_front_fx_overlay.draw_rect(br, b_accent, false, 2.0)
				_front_fx_overlay.draw_string(font, Vector2(bx, by + 16.5), _active_action_bubble, HORIZONTAL_ALIGNMENT_CENTER, bw, 12, Color("#FFF8EB"))

	# Planned melee pursuit arrows (shows exact 2D pursuit destination instead of fake empty red boxes)
	if _active_enemy_uid == -1 and _state != null:
		for pe: Dictionary in _state.get_alive_enemies():
			if not bool(pe.get("planned_pursuit", false)):
				continue
			var p_dest: int = int(pe.get("planned_pursuit_dest", -1))
			if p_dest < 0 or p_dest >= GRID_SIZE:
				continue
			var is_hov_p: bool = (int(pe.get("uid", -1)) == _hovered_enemy_uid)
			var p_alpha: float = 0.92 if is_hov_p else 0.54
			var p_a: Vector2 = get_tile_foot_local(int(pe.get("tile", 0))) - Vector2(0.0, 10.0)
			var p_b: Vector2 = get_tile_foot_local(p_dest) - Vector2(0.0, 10.0)
			var p_col: Color = Color(1.45, 0.85, 0.26, p_alpha)
			_front_fx_overlay.draw_line(p_a, p_b, p_col, 3.2 if is_hov_p else 2.2, true)
			var pv: Vector2 = (p_b - p_a).normalized()
			if pv.length() > 0.1:
				var pp: Vector2 = Vector2(-pv.y, pv.x)
				_front_fx_overlay.draw_colored_polygon(PackedVector2Array([p_b, p_b - pv * 12.0 + pp * 6.5, p_b - pv * 12.0 - pp * 6.5]), p_col)
			var dq: PackedVector2Array = get_tile_quad(p_dest)
			_front_fx_overlay.draw_polyline(PackedVector2Array([dq[0], dq[1], dq[2], dq[3], dq[0]]), Color(1.45, 0.85, 0.26, p_alpha * 0.85), 2.0, true)

	# Hovered enemy intent arcs: land above the "危 N" label with a translucent target ring so text stays unobstructed
	if _hovered_enemy_uid != -1 and _state != null:
		var he: Dictionary = _state.get_enemy_by_uid(_hovered_enemy_uid)
		if not he.is_empty() and not bool(he.get("planned_pursuit", false)):
			var edef: Dictionary = _state.gd.get_enemy(str(he.get("enemy_id", "")))
			var acts: Array = edef.get("actions", []) as Array
			if not acts.is_empty():
				var act: Dictionary = acts[int(he.get("action_index", 0)) % acts.size()] as Dictionary
				var from_p: Vector2 = get_tile_center_global(int(he.get("tile", 0))) - global_position
				for tg: int in GridSystem.compute_enemy_intent_tiles(_state, he, act):
					var q_tg: PackedVector2Array = get_tile_quad(tg)
					var top_mid: Vector2 = (q_tg[0] + q_tg[1]) * 0.5
					var to_p: Vector2 = top_mid.lerp(get_tile_foot_local(tg), 0.36)
					var mid: Vector2 = (from_p + to_p) * 0.5 - Vector2(0.0, 26.0)
					_front_fx_overlay.draw_polyline(PackedVector2Array([from_p, mid, to_p]), Color(1.45, 0.28, 0.30, 0.58), 2.2, true)
					_front_fx_overlay.draw_arc(to_p, 5.5, 0.0, TAU, 16, Color(1.0, 0.78, 0.32, 0.72), 1.6, true)

	# Push / pull trajectory preview arrow (2D: away from / toward the player)
	if _preview_push_tile >= 0 and _preview_push_delta != 0 and _state != null:
		var src: int = _preview_push_tile
		var dir: Vector2i = GridSystem.direction_away(_state, _state.player_tile, src) if _preview_push_delta > 0 else GridSystem.direction_toward(_state, src, _state.player_tile)
		var dst: int = src
		var hit_wall: bool = false
		for _k: int in range(absi(_preview_push_delta)):
			var n: int = GridSystem.step(_state, dst, dir)
			if n < 0:
				hit_wall = true
				break
			dst = n
		var lift: Vector2 = Vector2(0.0, -34.0)
		var p_a: Vector2 = get_tile_foot_local(src) + lift
		var p_b: Vector2 = get_tile_foot_local(dst) + lift
		if dst == src:
			p_b = p_a + Vector2(float(dir.x), float(dir.y) * 0.5) * 46.0
		_front_fx_overlay.draw_line(p_a, p_b, Color(0.52, 1.15, 1.65, 0.90), 5.0, true)
		var adir: Vector2 = (p_b - p_a).normalized()
		if adir.length() > 0.1:
			var perp: Vector2 = Vector2(-adir.y, adir.x)
			_front_fx_overlay.draw_colored_polygon(PackedVector2Array([p_b, p_b - adir * 16.0 + perp * 9.0, p_b - adir * 16.0 - perp * 9.0]), Color("#BAE6FD"))
			if hit_wall:
				_front_fx_overlay.draw_line(p_b + perp * 14.0, p_b - perp * 14.0, Color(1.6, 0.6, 0.4, 0.9), 3.0)


func _draw_ground_fx_on(canvas: Control, tile_idx: int, te: Dictionary, font: Font) -> void:
	var kind: String = str(te.get("kind", ""))
	if kind == "":
		return
	var q: PackedVector2Array = get_tile_quad(tile_idx)
	var col: Color = UiTheme.tile_badge_color(te)
	var c: Vector2 = get_tile_foot_local(tile_idx)
	var tw: float = maxf(30.0, q[2].x - q[3].x)
	var th: float = maxf(12.0, q[3].y - q[0].y)
	var rs: float = clampf(tw / 200.0, 0.55, 1.2)
	var base_y: float = c.y + th * 0.18
	# Soft tint so the marked tile reads on the painted floor
	canvas.draw_colored_polygon(q, Color(col.r, col.g, col.b, 0.12))
	var glow_rect: Rect2 = Rect2(c - Vector2(tw * 0.48, th * 0.56), Vector2(tw * 0.96, th * 1.12))
	if kind == "fire" or kind == "lava" or bool(te.get("molten_cage", false)):
		# Smooth GradientTexture2D radial fire/lava light (zero concentric banding!)
		if _fx_glow_tex != null:
			var glow_col: Color = Color(1.65, 0.36, 0.10, 0.46) if kind == "lava" else Color(1.75, 0.62, 0.18, 0.38)
			canvas.draw_texture_rect(_fx_glow_tex, glow_rect, false, glow_col)
		if kind == "lava":
			# Cracked basalt crust + pulsing incandescent magma fissures + rising crimson heat haze
			var lp_pulse: float = 0.72 + 0.28 * sin(_anim_t * 4.6 + float(tile_idx))
			var crack_a: PackedVector2Array = PackedVector2Array([
				q[3].lerp(q[0], 0.25).lerp(c, 0.18),
				c + Vector2(-tw * 0.14, -th * 0.08),
				c + Vector2(tw * 0.08, th * 0.10),
				q[2].lerp(q[1], 0.42).lerp(c, 0.16),
			])
			var crack_b: PackedVector2Array = PackedVector2Array([
				c + Vector2(-tw * 0.06, -th * 0.22),
				c + Vector2(tw * 0.02, th * 0.02),
				c + Vector2(-tw * 0.10, th * 0.22),
			])
			canvas.draw_polyline(crack_a, Color(1.85, 0.42, 0.10, 0.82 * lp_pulse), 3.4, true)
			canvas.draw_polyline(crack_a, Color(2.0, 1.48, 0.48, 0.92 * lp_pulse), 1.4, true)
			canvas.draw_polyline(crack_b, Color(1.85, 0.52, 0.14, 0.78 * lp_pulse), 2.4, true)
			for hm: int in range(4):
				var hy: float = base_y - fmod(_anim_t * 24.0 + float(hm) * 16.0, 48.0 * rs)
				var hx: float = c.x + sin(_anim_t * 2.5 + float(hm) * 1.9) * tw * 0.24
				canvas.draw_circle(Vector2(hx, hy), 7.0 * rs, Color(0.55, 0.12, 0.08, 0.22))
		# Smooth layered glowing flame ribbons + rising gradient ember sparks (zero sharp spikes!)
		var n_ribbons: int = 6 if kind == "lava" else 5
		var segs: int = 5
		for f_i: int in range(n_ribbons):
			var u_x: float = float(f_i) / float(maxi(1, n_ribbons - 1))
			var fx: float = lerpf(c.x - tw * 0.33, c.x + tw * 0.33, u_x)
			var ph: float = float(f_i) * 1.65 + float(tile_idx) * 0.9
			var fh: float = ((38.0 if kind == "lava" else 30.0) + sin(_anim_t * 6.2 + ph) * 6.5) * rs
			var base_w: float = (12.0 if kind == "lava" else 10.0) * rs
			if _fx_glow_tex != null:
				var br_g: float = base_w * 1.9
				canvas.draw_texture_rect(_fx_glow_tex, Rect2(Vector2(fx - br_g, base_y - br_g * 0.72), Vector2(br_g * 2.0, br_g * 1.25)), false, Color(1.75, 0.52, 0.14, 0.32))
			for s_i: int in range(segs):
				var v0: float = float(s_i) / float(segs)
				var v1: float = float(s_i + 1) / float(segs)
				var sw0: float = sin(_anim_t * 6.8 + ph + v0 * 2.8) * 5.0 * rs * v0
				var sw1: float = sin(_anim_t * 6.8 + ph + v1 * 2.8) * 5.0 * rs * v1
				var w0: float = base_w * sin((1.0 - v0 * 0.88) * PI * 0.5)
				var w1: float = base_w * sin((1.0 - v1 * 0.88) * PI * 0.5) * 0.78
				var p0: Vector2 = Vector2(fx + sw0, base_y - fh * v0)
				var p1: Vector2 = Vector2(fx + sw1, base_y - fh * v1)
				var a_out: float = (1.0 - v0 * 0.65) * 0.52
				var col_out: Color = Color(1.65, 0.36, 0.10, a_out).lerp(Color(1.90, 0.72, 0.18, a_out * 0.85), v0)
				canvas.draw_colored_polygon(PackedVector2Array([
					p0 + Vector2(-w0, 0.0), p1 + Vector2(-w1, 0.0), p1 + Vector2(w1, 0.0), p0 + Vector2(w0, 0.0),
				]), col_out)
				if v1 <= 0.82:
					var iw0: float = w0 * 0.48
					var iw1: float = w1 * 0.42
					var a_in: float = (1.0 - v0 * 0.72) * 0.74
					canvas.draw_colored_polygon(PackedVector2Array([
						p0 + Vector2(-iw0, 0.0), p1 + Vector2(-iw1, 0.0), p1 + Vector2(iw1, 0.0), p0 + Vector2(iw0, 0.0),
					]), Color(2.0, 1.42, 0.52, a_in))
		# Rising glowing ember sparks with smooth sinusoidal fade
		for em_i: int in range(8):
			var e_ph: float = fmod(_anim_t * (0.68 + float(em_i % 3) * 0.14) + float(em_i) * 0.17 + float(tile_idx) * 0.13, 1.0)
			var ex: float = lerpf(c.x - tw * 0.34, c.x + tw * 0.34, float(em_i) / 7.0) + sin(_anim_t * 3.8 + float(em_i) * 2.1) * 6.0 * rs
			var ey: float = base_y - e_ph * 54.0 * rs
			var ea: float = sin(e_ph * PI)
			var er: float = (2.6 - e_ph * 1.1) * rs
			if _fx_glow_tex != null:
				canvas.draw_texture_rect(_fx_glow_tex, Rect2(Vector2(ex - er * 2.6, ey - er * 2.6), Vector2(er * 5.2, er * 5.2)), false, Color(1.95, 0.78, 0.20, ea * 0.55))
			canvas.draw_circle(Vector2(ex, ey), maxf(1.0, er), Color(2.0, 1.56, 0.68, ea * 0.92))
	if kind == "gravity_well" or kind == "singularity_well" or bool(te.get("molten_cage", false)):
		# Smooth GradientTexture2D gravity accretion halo (0 concentric ring banding!) + swirling arcs + icon
		if _fx_glow_tex != null:
			var g_pulse: float = 0.82 + 0.18 * sin(_anim_t * 3.8 + float(tile_idx))
			canvas.draw_texture_rect(_fx_glow_tex, glow_rect, false, Color(0.56, 0.26, 1.35, 0.44 * g_pulse))
		canvas.draw_set_transform(c, 0.0, Vector2(1.0, th / tw * 1.22))
		var rad: float = tw * 0.32 + sin(_anim_t * 4.4) * 3.5 * rs
		canvas.draw_arc(Vector2.ZERO, rad, _anim_t * 1.4, _anim_t * 1.4 + PI * 1.45, 28, Color(1.15, 0.62, 1.92, 0.82), 3.4, true)
		canvas.draw_arc(Vector2.ZERO, rad * 0.70, -_anim_t * 2.3, -_anim_t * 2.3 + PI * 1.35, 24, Color(1.68, 1.24, 2.0, 0.88), 2.4, true)
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var gw_tex: Texture2D = ArtRegistry.get_icon_texture("tile_gravity_well")
		if gw_tex != null:
			var gsz: float = clampf(26.0 * rs, 18.0, 28.0)
			canvas.draw_texture_rect(gw_tex, Rect2(c - Vector2(gsz * 0.5, gsz * 0.55), Vector2(gsz, gsz)), false, Color(1.0, 1.0, 1.0, 0.86))
	if kind == "oxygen":
		# Soft cyan mist + gently rising translucent bubbles with specular highlights + tile_oxygen icon
		if _fx_glow_tex != null:
			canvas.draw_texture_rect(_fx_glow_tex, glow_rect, false, Color(0.26, 0.84, 1.15, 0.34))
		for b_i: int in range(7):
			var b_phase: float = fmod(_anim_t * 0.62 + float(b_i) * 0.19 + float(tile_idx) * 0.11, 1.0)
			var by: float = base_y - b_phase * 58.0 * rs
			var bx: float = c.x - tw * 0.34 + float(b_i) * (tw * 0.68 / 6.0) + sin(_anim_t * 2.8 + float(b_i) * 1.5) * 4.5 * rs
			var br: float = (4.2 + sin(float(b_i) * 2.1) * 1.6) * rs
			var ba: float = sin(b_phase * PI) * 0.72
			canvas.draw_circle(Vector2(bx, by), br, Color(0.42, 1.18, 1.55, ba * 0.34))
			canvas.draw_arc(Vector2(bx, by), br, 0.0, TAU, 12, Color(0.75, 1.48, 1.85, ba * 0.88), 1.2, true)
			canvas.draw_circle(Vector2(bx - br * 0.32, by - br * 0.32), br * 0.25, Color(1.9, 2.0, 2.0, ba * 0.9))
		var ox_tex: Texture2D = ArtRegistry.get_icon_texture("tile_oxygen")
		if ox_tex != null:
			var osz: float = clampf(24.0 * rs, 18.0, 26.0)
			canvas.draw_texture_rect(ox_tex, Rect2(c - Vector2(osz * 0.5, osz * 0.55), Vector2(osz, osz)), false, Color(1.0, 1.0, 1.0, 0.86))
	if kind == "accel_rail":
		var la: Vector2 = q[3].lerp(q[0], 0.30)
		var lb: Vector2 = q[2].lerp(q[1], 0.30)
		var ua: Vector2 = q[3].lerp(q[0], 0.70)
		var ub: Vector2 = q[2].lerp(q[1], 0.70)
		canvas.draw_line(la.lerp(lb, 0.06), la.lerp(lb, 0.94), Color(0.48, 1.22, 1.65, 0.55), 2.5)
		canvas.draw_line(ua.lerp(ub, 0.06), ua.lerp(ub, 0.94), Color(0.48, 1.22, 1.65, 0.55), 2.5)
		var shift_t: float = fmod(_anim_t * 0.6, 0.25)
		for a_i: int in range(4):
			var at: float = 0.12 + float(a_i) * 0.22 + shift_t
			if at > 0.92:
				continue
			var mid_l: Vector2 = q[3].lerp(q[0], 0.5)
			var mid_r: Vector2 = q[2].lerp(q[1], 0.5)
			var ap: Vector2 = mid_l.lerp(mid_r, at)
			canvas.draw_polyline(PackedVector2Array([
				ap + Vector2(-6.0, -th * 0.18), ap + Vector2(6.0, 0.0), ap + Vector2(-6.0, th * 0.18),
			]), Color(0.82, 1.48, 1.85, 0.90), 2.6, true)
	if kind == "emp_field":
		var ep_pulse: float = 0.68 + 0.32 * sin(_anim_t * 7.2 + float(tile_idx))
		var e_out: PackedVector2Array = PackedVector2Array([q[0], q[1], q[2], q[3], q[0]])
		if _fx_glow_tex != null:
			canvas.draw_texture_rect(_fx_glow_tex, glow_rect, false, Color(0.46, 0.32, 1.25, 0.32 * ep_pulse))
		canvas.draw_colored_polygon(q, Color(0.32, 0.20, 0.72, 0.18 * ep_pulse))
		canvas.draw_polyline(e_out, Color(0.45, 0.96, 1.55, 0.90 * ep_pulse), 2.4, true)
		# Internal electromagnetic mesh grid lines
		for gi_e: int in range(1, 3):
			var gu: float = float(gi_e) / 3.0
			canvas.draw_line(q[0].lerp(q[1], gu), q[3].lerp(q[2], gu), Color(0.55, 0.78, 1.45, 0.36 * ep_pulse), 1.1)
			canvas.draw_line(q[0].lerp(q[3], gu), q[1].lerp(q[2], gu), Color(0.75, 0.52, 1.55, 0.36 * ep_pulse), 1.1)
		# Dual jumping jagged electric arcs
		for arc_i: int in range(2):
			var v_off: float = 0.32 if arc_i == 0 else 0.68
			var lx0: Vector2 = q[3].lerp(q[0], v_off).lerp(c, 0.12)
			var lx1: Vector2 = q[2].lerp(q[1], v_off).lerp(c, 0.12)
			var zig: PackedVector2Array = PackedVector2Array()
			for zi: int in range(7):
				var u: float = float(zi) / 6.0
				var zp: Vector2 = lx0.lerp(lx1, u)
				if zi > 0 and zi < 6:
					var jag: float = sin(_anim_t * 21.0 + float(zi) * 2.9 + float(arc_i) * 3.7 + float(tile_idx))
					zp.y += jag * th * 0.24
				zig.append(zp)
			canvas.draw_polyline(zig, Color(0.50, 1.38, 1.95, 0.90 * ep_pulse), 2.2, true)
			canvas.draw_polyline(zig, Color(1.65, 1.15, 2.0, 0.80 * ep_pulse), 1.0, true)

	# Compact rounded terrain badge fixed to BOTTOM-LEFT corner (never overlaps top-right 危 XXX or center unit feet!)
	if font != null:
		var lbl: String = UiTheme.tile_badge_text(te)
		var pill_icon: Texture2D = ArtRegistry.get_status_icon(kind)
		var icon_sz: float = 12.0 if pill_icon != null else 0.0
		var txt_w: float = font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		var pill_w: float = clampf(txt_w + icon_sz + 14.0, 56.0, minf(108.0, tw * 0.78))
		var pill_x: float = clampf(q[3].x + 4.0, q[3].x + 2.0, q[2].x - pill_w - 3.0)
		var pill_r: Rect2 = Rect2(pill_x, q[3].y - 17.5, pill_w, 15.5)
		var pill_sb: StyleBoxFlat = UiTheme.make_box(Color(0.04, 0.06, 0.10, 0.90), Color(col.r, col.g, col.b, 0.92), 1, 4, 0, 0)
		canvas.draw_style_box(pill_sb, pill_r)
		if pill_icon != null:
			canvas.draw_texture_rect(pill_icon, Rect2(pill_r.position.x + 3.0, pill_r.position.y + 1.8, icon_sz, icon_sz), false)
		canvas.draw_string(font, Vector2(pill_r.position.x + 3.0 + icon_sz, pill_r.position.y + 11.2), lbl, HORIZONTAL_ALIGNMENT_CENTER, pill_r.size.x - 6.0 - icon_sz, 8, col.lerp(Color.WHITE, 0.30))
