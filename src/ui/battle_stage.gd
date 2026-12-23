class_name BattleStage
extends Control

signal tile_clicked(tile_index: int)
signal tile_hovered(tile_index: int)

const GRID_SIZE: int = 6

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

var _anim_t: float = 0.0
var _combo_step: int = 0
var _intro_bg_tween: Tween = null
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
	_bg_rect.z_index = 0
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
	_back_atmo.z_index = 1
	_back_atmo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back_atmo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_back_atmo.draw.connect(_draw_back_atmosphere)
	add_child(_back_atmo)

	# Depth layer 2: seamless floor fade + diegetic brass deck seams & danger telegraphs
	var fx_bg: Control = Control.new()
	fx_bg.name = "StageDrawLayer"
	fx_bg.z_index = 2
	fx_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx_bg.draw.connect(_draw_stage_overlay)
	add_child(fx_bg)
	_stage_overlay = fx_bg

	_summon_holder = Control.new()
	_summon_holder.z_index = 4
	_summon_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_summon_holder.position = Vector2(28.0, 74.0)
	_summon_holder.size = Vector2(260.0, 92.0)
	add_child(_summon_holder)

	_rng.seed = 2026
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


func _deck_floor_y() -> float:
	# Clean vertical clearance so unit HP bars & status chips NEVER kiss hand cards!
	var top_safe: float = 64.0
	var bot_safe: float = maxf(top_safe + 245.0, size.y - 286.0)
	return bot_safe


func get_tile_rect(tile_idx: int) -> Rect2:
	var max_span: float = minf(size.x - 56.0, 1220.0)
	var usable_span: float = maxf(640.0, max_span)
	var gap: float = 10.0
	var tw: float = (usable_span - gap * float(GRID_SIZE - 1)) / float(GRID_SIZE)
	var start_x: float = (size.x - usable_span) * 0.5
	var floor_y: float = _deck_floor_y()
	var top_y: float = clampf(size.y * 0.11, 58.0, 96.0)
	var th: float = minf(386.0, floor_y - top_y)
	var x: float = start_x + float(tile_idx) * (tw + gap)
	var y: float = floor_y - th
	return Rect2(x, y, tw, th)


func get_tile_center_global(tile_idx: int) -> Vector2:
	var r: Rect2 = get_tile_rect(clampi(tile_idx, 0, GRID_SIZE - 1))
	return global_position + r.position + Vector2(r.size.x * 0.5, r.size.y * 0.48)


func get_tile_at_local_pos(pos: Vector2) -> int:
	for i: int in range(GRID_SIZE):
		if get_tile_rect(i).grow(6.0).has_point(pos):
			return i
	return -1


func get_unit_token_count() -> int:
	return _tokens.size()


func get_tooltip_at_tile(tile_idx: int) -> Dictionary:
	if _state == null or tile_idx < 0 or tile_idx >= GRID_SIZE:
		return {}
	var occ: Dictionary = _state.get_entity_at_tile(tile_idx)
	var kind: String = str(occ.get("kind", ""))
	if kind == "player" and _tokens.has("player"):
		return _tokens["player"].get_tooltip_data(_state)
	if kind == "enemy":
		var tk: String = "e_%d" % int(occ.get("uid", -1))
		if _tokens.has(tk):
			return _tokens[tk].get_tooltip_data(_state)
	if kind == "obstacle":
		var ok: String = "o_%d" % int(occ.get("uid", -1))
		if _tokens.has(ok):
			return _tokens[ok].get_tooltip_data(_state)
	var te: Dictionary = _state.tile_effects[tile_idx]
	var tkind: String = str(te.get("kind", ""))
	if tkind != "":
		var tdef: Dictionary = _state.gd.get_tile(tkind)
		return {
			"title": UiTheme.tile_badge_text(te),
			"color": UiTheme.tile_badge_color(te),
			"body": str(tdef.get("desc", "")),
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
		_bg_rect.texture = ArtRegistry.get_backdrop_for_encounter(state.gd, state.encounter_id)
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
	if _hover_tile >= 0 and _hover_tile < GRID_SIZE:
		var h_occ: Dictionary = state.get_entity_at_tile(_hover_tile)
		if str(h_occ.get("kind", "")) == "enemy":
			_hovered_enemy_uid = int(h_occ.get("uid", -1))

	for e: Dictionary in state.get_alive_enemies():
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
	p_tok.z_index = 4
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
		etok.z_index = 4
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
		otok.z_index = 3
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
		_front_fx_overlay.z_index = 3
		_front_fx_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_front_fx_overlay.draw.connect(_draw_front_terrain_fx)
		add_child(_front_fx_overlay)
	if _front_atmo == null:
		_front_atmo = Control.new()
		_front_atmo.name = "FrontAtmosphere"
		_front_atmo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_front_atmo.z_index = 7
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


func _token_rect(tile_idx: int, sz_tiles: int, def_id: String = "") -> Rect2:
	var r0: Rect2 = get_tile_rect(clampi(tile_idx, 0, GRID_SIZE - 1))
	var r1: Rect2 = get_tile_rect(clampi(tile_idx + sz_tiles - 1, 0, GRID_SIZE - 1))
	var full: Rect2 = r0.merge(r1)
	var floor_y: float = _deck_floor_y() + UnitToken.HUD_STRIP_H - 6.0
	var scale_h: float = float(UNIT_HEIGHT_SCALE.get(def_id, 0.90))
	var base_body_h: float = clampf(size.y * 0.43, 210.0, 326.0)
	var body_h: float = clampf(base_body_h * scale_h, 130.0, minf(360.0, floor_y - 62.0))
	var tok_h: float = body_h + UnitToken.HUD_STRIP_H
	var tok_y: float = maxf(58.0, floor_y - tok_h)
	return Rect2(full.position.x + 2.0, tok_y, full.size.x - 4.0, tok_h)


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
		var f_pos: Vector2 = get_tile_center_global(int(ev.get("from_tile", 0)))
		var to_t: int = int(ev.get("to_tile", 0))
		var t_pos: Vector2 = get_tile_center_global(to_t)
		var dir_x: float = signf(t_pos.x - f_pos.x)
		vfx.spawn_dust_puff(Vector2(f_pos.x, _deck_floor_y() - 6.0), dir_x, 7)
		vfx.spawn_dust_puff(Vector2(t_pos.x, _deck_floor_y() - 6.0), -dir_x, 5)
	elif t == "tile_place":
		var tp_pos: Vector2 = Vector2(get_tile_center_global(int(ev.get("tile", 0))).x, _deck_floor_y() - 10.0)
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
			elif elem_s == "gravity":
				vfx.spawn_gravity_implosion(dpos, 118.0 if heavy else 88.0, heavy)
			else:
				vfx.spawn_beam(hero_p, dpos, col, 0.20)
				vfx.spawn_slash(dpos, _rng.randf_range(-0.55, 0.55), 104.0 if heavy else 76.0, col, heavy)
			if _tokens.has("player"):
				_tokens["player"].play_lunge(1.0, vfx)

		if is_weak:
			vfx.spawn_crit_lines(dpos, 134.0, UiTheme.COL_GOLD)
			vfx.spawn_slash(dpos, 0.72, 112.0, Color(1.95, 1.35, 0.35), true)
			juice.punch_zoom(0.032, 0.22)

		if dmg > 0:
			vfx.spawn_number(dpos, "-%d%s" % [dmg, " 弱点!" if is_weak else ""], col, 1.44 if is_weak else (1.28 if heavy else 1.06))
			vfx.spawn_burst(dpos, 30 if heavy else 16, col, 380.0 if heavy else 260.0, Vector2(1.0, -0.35))
			vfx.spawn_dust_puff(Vector2(dpos.x, _deck_floor_y() - 6.0), 1.0, 6 if heavy else 3)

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
		vfx.spawn_dust_puff(Vector2(cpos.x, _deck_floor_y() - 6.0), 0.0, 9)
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
		vfx.spawn_dust_puff(Vector2(bpos.x, _deck_floor_y() - 6.0), 0.0, 12)
		vfx.spawn_number(bpos, "爆炸!", UiTheme.COL_GOLD, 1.52)
		juice.add_trauma(0.78)
		juice.punch_zoom(0.036, 0.26)
		juice.hit_stop(0.064, 0.08)
		sfx.play("explosion", -3.5)
	elif t == "reaction":
		var rpos: Vector2 = get_tile_center_global(int(ev.get("tile", 0)))
		var rid: String = str(ev.get("id", ""))
		var rtxt: String = "爆燃!" if rid == "deflagration" else ("熔核囚笼!" if rid == "molten_cage" else ("超重弹珠!" if rid == "heavy_pinball" else "火势助推!"))
		var rcol: Color = UiTheme.COL_THERMAL if rid != "heavy_pinball" else UiTheme.COL_GRAVITY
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


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var idx: int = get_tile_at_local_pos(mm.position)
		if idx != _hover_tile:
			_hover_tile = idx
			tile_hovered.emit(idx)
			_queue_all_redraws()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var idx: int = get_tile_at_local_pos(mb.position)
			if idx >= 0:
				tile_clicked.emit(idx)
				accept_event()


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
		_stage_overlay.draw_rect(Rect2(2.0, 56.0, w - 4.0, h - 294.0), Color(1.35, 0.88, 0.24, 0.34 * pulse_oc), false, 2.5)

	var font: Font = theme.default_font if (theme != null and theme.default_font != null) else ThemeDB.fallback_font
	var floor_y: float = _deck_floor_y()

	# Subtle diegetic brushed-brass deck seams & corner brackets (lets painted floor shine!)
	for i: int in range(GRID_SIZE):
		var r: Rect2 = get_tile_rect(i)
		var is_danger: bool = _danger_dmg_map.has(i)
		var is_legal: bool = (_is_targeting and _legal_tiles.has(i))
		var is_hover: bool = (i == _hover_tile)

		var pad_top: float = floor_y - 38.0
		var pad_bot: float = floor_y + 4.0
		var inset: float = 10.0
		var trap: PackedVector2Array = PackedVector2Array([
			Vector2(r.position.x + inset, pad_top),
			Vector2(r.end.x - inset, pad_top),
			Vector2(r.end.x, pad_bot),
			Vector2(r.position.x, pad_bot),
		])

		if is_danger:
			var dp: float = 0.68 + 0.32 * sin(_anim_t * 6.0)
			_stage_overlay.draw_colored_polygon(trap, Color(0.75, 0.12, 0.14, 0.36 * dp))
			_stage_overlay.draw_polyline(PackedVector2Array([trap[0], trap[1], trap[2], trap[3], trap[0]]), Color(1.45, 0.32, 0.28, 0.85 * dp), 2.2, true)
			# Soft rising crimson telegraph beam curtain
			_stage_overlay.draw_rect(Rect2(r.position.x + 14.0, floor_y - 230.0, r.size.x - 28.0, 192.0), Color(0.95, 0.20, 0.18, 0.06 * dp))
			# Diagonal animated danger scanlines across pad floor only
			for s_idx: int in range(4):
				var sx: float = r.position.x + 16.0 + float(s_idx) * ((r.size.x - 42.0) / 3.5) + fmod(_anim_t * 18.0, 16.0) * 0.4
				_stage_overlay.draw_line(Vector2(sx, pad_bot - 4.0), Vector2(sx + 10.0, pad_top + 6.0), Color(1.45, 0.42, 0.32, 0.42 * dp), 2.4)
			if font != null:
				var dp_r: Rect2 = Rect2(r.position.x + r.size.x * 0.5 - 28.0, pad_bot - 14.0, 56.0, 14.0)
				_stage_overlay.draw_rect(dp_r, Color(0.18, 0.04, 0.05, 0.88))
				_stage_overlay.draw_rect(dp_r, Color(0.95, 0.30, 0.28, 0.88), false, 1.0)
				_stage_overlay.draw_string(font, Vector2(dp_r.position.x, dp_r.position.y + 10.5), "危 %d" % int(_danger_dmg_map[i]), HORIZONTAL_ALIGNMENT_CENTER, dp_r.size.x, 9, Color("#FEE2E2"))
		elif is_legal:
			var lp: float = 0.72 + 0.28 * sin(_anim_t * 5.2)
			var lcol: Color = Color(1.35, 0.96, 0.28, 0.96) if is_hover else Color(0.28, 1.38, 0.86, 0.86 * lp)
			_stage_overlay.draw_colored_polygon(trap, Color(0.10, 0.42, 0.28, 0.40 if is_hover else 0.26))
			_stage_overlay.draw_polyline(PackedVector2Array([trap[0], trap[1], trap[2], trap[3], trap[0]]), lcol, 2.8, true)
			# Crisp breathing corner reticle brackets
			var br: float = 18.0
			var by0: float = r.position.y + 38.0
			_stage_overlay.draw_line(Vector2(r.position.x + 6.0, by0), Vector2(r.position.x + 6.0 + br, by0), lcol, 3.0)
			_stage_overlay.draw_line(Vector2(r.position.x + 6.0, by0), Vector2(r.position.x + 6.0, by0 + br), lcol, 3.0)
			_stage_overlay.draw_line(Vector2(r.end.x - 6.0, by0), Vector2(r.end.x - 6.0 - br, by0), lcol, 3.0)
			_stage_overlay.draw_line(Vector2(r.end.x - 6.0, by0), Vector2(r.end.x - 6.0, by0 + br), lcol, 3.0)
		else:
			# Delicate idle antique-brass deck seams only (no ugly boxy opaque plate!)
			_stage_overlay.draw_colored_polygon(trap, Color(0.03, 0.04, 0.07, 0.22))
			var seam_c: Color = Color(0.68, 0.54, 0.34, 0.30)
			_stage_overlay.draw_line(trap[0], trap[1], Color(seam_c.r, seam_c.g, seam_c.b, 0.16), 1.0)
			_stage_overlay.draw_line(trap[3], trap[2], seam_c, 1.3)
			# Tiny corner brass floor ticks
			_stage_overlay.draw_polyline(PackedVector2Array([trap[3] + Vector2(0, -10), trap[3], trap[3] + Vector2(14, 0)]), Color(0.82, 0.64, 0.38, 0.52), 1.8)
			_stage_overlay.draw_polyline(PackedVector2Array([trap[2] + Vector2(0, -10), trap[2], trap[2] + Vector2(-14, 0)]), Color(0.82, 0.64, 0.38, 0.52), 1.8)

		if font != null:
			_stage_overlay.draw_string(font, Vector2(r.position.x + 8.0, pad_bot - 6.0), "%d" % i, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.80, 0.72, 0.58, 0.44))


func _draw_front_terrain_fx() -> void:
	if _front_fx_overlay == null:
		return
	var font: Font = theme.default_font if (theme != null and theme.default_font != null) else ThemeDB.fallback_font
	var floor_y: float = _deck_floor_y()
	if _state != null:
		for i: int in range(GRID_SIZE):
			var te: Dictionary = _state.tile_effects[i] if i < _state.tile_effects.size() else {}
			if str(te.get("kind", "")) == "":
				continue
			var r: Rect2 = get_tile_rect(i)
			_draw_ground_fx_on(_front_fx_overlay, r, floor_y, te, font)

	# Hovered enemy intent arc
	if _hovered_enemy_uid != -1 and _state != null:
		var he: Dictionary = _state.get_enemy_by_uid(_hovered_enemy_uid)
		if not he.is_empty():
			var edef: Dictionary = _state.gd.get_enemy(str(he.get("enemy_id", "")))
			var acts: Array = edef.get("actions", []) as Array
			if not acts.is_empty():
				var act: Dictionary = acts[int(he.get("action_index", 0)) % acts.size()] as Dictionary
				var from_r: Rect2 = get_tile_rect(int(he.get("tile", 0)))
				var from_p: Vector2 = from_r.position + Vector2(from_r.size.x * 0.5, 42.0)
				for tg: int in GridSystem.compute_enemy_intent_tiles(_state, he, act):
					var tr: Rect2 = get_tile_rect(tg)
					var to_p: Vector2 = Vector2(tr.position.x + tr.size.x * 0.5, floor_y - 20.0)
					_front_fx_overlay.draw_line(from_p, to_p, Color(1.45, 0.28, 0.30, 0.78), 3.0, true)
					_front_fx_overlay.draw_circle(to_p, 6.5, UiTheme.COL_GOLD)

	# Push/Pull trajectory preview arrow
	if _preview_push_tile >= 0 and _preview_push_delta != 0:
		var src_r: Rect2 = get_tile_rect(_preview_push_tile)
		var dst_idx: int = clampi(_preview_push_tile + _preview_push_delta, 0, GRID_SIZE - 1)
		var dst_r: Rect2 = get_tile_rect(dst_idx)
		var p_a: Vector2 = Vector2(src_r.position.x + src_r.size.x * 0.5, floor_y - 105.0)
		var p_b: Vector2 = Vector2(dst_r.position.x + dst_r.size.x * 0.5, floor_y - 105.0)
		if _preview_push_tile + _preview_push_delta >= GRID_SIZE:
			p_b = Vector2(size.x - 18.0, p_a.y)
		elif _preview_push_tile + _preview_push_delta < 0:
			p_b = Vector2(18.0, p_a.y)
		_front_fx_overlay.draw_line(p_a, p_b, Color(0.52, 1.15, 1.65, 0.90), 5.0, true)
		var dir: Vector2 = (p_b - p_a).normalized()
		if dir.length() > 0.1:
			var perp: Vector2 = Vector2(-dir.y, dir.x)
			_front_fx_overlay.draw_colored_polygon(PackedVector2Array([p_b, p_b - dir * 16.0 + perp * 9.0, p_b - dir * 16.0 - perp * 9.0]), Color("#BAE6FD"))


func _draw_ground_fx_on(canvas: Control, r: Rect2, floor_y: float, te: Dictionary, font: Font) -> void:
	var kind: String = str(te.get("kind", ""))
	if kind == "":
		return
	var col: Color = UiTheme.tile_badge_color(te)
	var cx: float = r.position.x + r.size.x * 0.5
	var base_y: float = floor_y - 4.0
	if kind == "fire" or kind == "lava" or bool(te.get("molten_cage", false)):
		# Warm molten floor bounce glow + layered HDR flame tongues
		canvas.draw_set_transform(Vector2(cx, base_y - 6.0), 0.0, Vector2(1.0, 0.28))
		canvas.draw_circle(Vector2.ZERO, r.size.x * 0.44, Color(1.6, 0.52, 0.14, 0.30))
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for f_i: int in range(7):
			var fx: float = r.position.x + 18.0 + float(f_i) * ((r.size.x - 36.0) / 6.0)
			var fh: float = (44.0 if kind == "lava" else 30.0) + sin(_anim_t * 9.0 + float(f_i) * 1.4) * 9.0
			canvas.draw_colored_polygon(PackedVector2Array([
				Vector2(fx - 12.0, base_y), Vector2(fx + sin(_anim_t * 7.0 + float(f_i)) * 4.0, base_y - fh), Vector2(fx + 12.0, base_y),
			]), Color(1.55, 0.36, 0.10, 0.72))
			canvas.draw_colored_polygon(PackedVector2Array([
				Vector2(fx - 6.0, base_y), Vector2(fx, base_y - fh * 0.58), Vector2(fx + 6.0, base_y),
			]), Color(1.95, 1.32, 0.42, 0.86))
	if kind == "gravity_well" or kind == "singularity_well" or bool(te.get("molten_cage", false)):
		canvas.draw_set_transform(Vector2(cx, base_y - 6.0), 0.0, Vector2(1.0, 0.28))
		var rad: float = 54.0 + sin(_anim_t * 4.8) * 5.0
		canvas.draw_circle(Vector2.ZERO, rad * 0.58, Color(0.06, 0.02, 0.12, 0.82))
		canvas.draw_arc(Vector2.ZERO, rad, 0.0, TAU, 32, Color(1.12, 0.60, 1.85, 0.88), 4.0, true)
		canvas.draw_arc(Vector2.ZERO, rad * 0.68, _anim_t * 2.5, _anim_t * 2.5 + PI * 1.4, 24, Color(1.75, 1.25, 2.0, 0.94), 3.0, true)
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if kind == "oxygen":
		for b_i: int in range(6):
			var by: float = base_y - fmod(_anim_t * 42.0 + float(b_i) * 14.0, 58.0)
			canvas.draw_circle(Vector2(r.position.x + 22.0 + float(b_i) * ((r.size.x - 44.0) / 5.0), by), 5.5, Color(0.45, 1.25, 1.65, 0.64))
	if kind == "accel_rail":
		var shift_x: float = fmod(_anim_t * 72.0, 28.0)
		canvas.draw_line(Vector2(r.position.x + 10.0, base_y - 12.0), Vector2(r.end.x - 10.0, base_y - 12.0), Color(0.48, 1.22, 1.65, 0.55), 2.5)
		canvas.draw_line(Vector2(r.position.x + 10.0, base_y + 2.0), Vector2(r.end.x - 10.0, base_y + 2.0), Color(0.48, 1.22, 1.65, 0.55), 2.5)
		for a_i: int in range(4):
			var ax: float = r.position.x + 12.0 + float(a_i) * 28.0 + shift_x * 0.36
			canvas.draw_polyline(PackedVector2Array([
				Vector2(ax, base_y - 11.0), Vector2(ax + 12.0, base_y - 5.0), Vector2(ax, base_y + 1.0),
			]), Color(0.82, 1.48, 1.85, 0.90), 2.8, true)

	# Compact terrain pill tucked cleanly in bottom-left/center gap below floor line (zero overlap with HP bar!)
	if font != null:
		var lbl: String = UiTheme.tile_badge_text(te)
		var pill_r: Rect2 = Rect2(cx - 46.0, floor_y + 42.0, 92.0, 14.0)
		canvas.draw_rect(pill_r, Color(0.04, 0.05, 0.09, 0.88))
		canvas.draw_rect(pill_r, col, false, 1.1)
		canvas.draw_string(font, Vector2(pill_r.position.x + 2.0, pill_r.position.y + 10.5), lbl, HORIZONTAL_ALIGNMENT_CENTER, pill_r.size.x - 4.0, 8, col.lerp(Color.WHITE, 0.25))
