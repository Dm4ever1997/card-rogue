class_name UnitToken
extends Control

const MESH_COLS: int = 24
const MESH_ROWS: int = 32
const HUD_STRIP_H: float = 48.0
## With the overhead/under-foot HUD hidden (top info bar is the single HP source) the token only
## reserves a thin pad below the boots so the feet land exactly on the tile centre.
const FOOT_PAD: float = 10.0

static var _shared_mesh: ArrayMesh = null

var entity_kind: String = "enemy" # player | enemy | obstacle
var uid: int = -1
var unit_def_id: String = ""
var size_tiles: int = 1
var current_tile: int = 0
var base_z_index: int = 5

var _hp: int = 1
var _max_hp: int = 1
var _shield: int = 0
var _dodge: int = 0
var _element: String = "kinetic"
var _weak_el: String = ""
var _resist_el: String = ""
var _burn_val: int = 0
var _burn_turns: int = 0
var _weaken: bool = false
var _collapse_stacks: int = 0
var _in_overdrive: bool = false
var _is_burning: bool = false
var _anim_t: float = 0.0
var _anim_phase: float = 0.0
var _wind_strength: float = 0.35
var _sprite_tex: Texture2D = null
var _sprite_aspect: float = 0.76
var _foot_norm: float = 0.992
var _intent_kind: String = "" # attack | attack_ff | shield | skill | ""
var _intent_value: String = ""
var _intent_col: Color = UiTheme.COL_DANGER

var _aura_particles: Array[Dictionary] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _mesh_view: Control = null
var _sprite_mat: ShaderMaterial = null
var _intent_crest: Control = null
var _bot_panel: Control = null
var _name_lbl: Label = null
var _hp_trail_bar: ProgressBar = null
var _hp_bar: ProgressBar = null
var _hp_num_lbl: Label = null
var _shield_badge: Control = null
var _status_strip: Control = null

var _move_tween: Tween = null
var _react_tween: Tween = null
var _lunge_tween: Tween = null
var _flash_tween: Tween = null
var _trail_tween: Tween = null
var _entry_tween: Tween = null
var _shield_tween: Tween = null
var _hp_shake_tween: Tween = null
var _dissolve_tween: Tween = null
var _lunge_lean: float = 0.0
var _squash_vec: Vector2 = Vector2.ONE
var _hit_recoil: float = 0.0
var _dying: bool = false
var hud_hidden: bool = true
var _occlusion_alpha: float = 1.0
var _fade_tween: Tween = null
var _acting_highlight: bool = false
var _hover_highlight: bool = false


static func _get_shared_mesh() -> ArrayMesh:
	if _shared_mesh != null:
		return _shared_mesh
	var verts: PackedVector2Array = PackedVector2Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	for r: int in range(MESH_ROWS + 1):
		var v: float = float(r) / float(MESH_ROWS)
		for c: int in range(MESH_COLS + 1):
			var u: float = float(c) / float(MESH_COLS)
			verts.append(Vector2(u, v))
			uvs.append(Vector2(u, v))
	var stride: int = MESH_COLS + 1
	for r: int in range(MESH_ROWS):
		for c: int in range(MESH_COLS):
			var i0: int = r * stride + c
			var i1: int = i0 + 1
			var i2: int = i0 + stride
			var i3: int = i2 + 1
			indices.append(i0); indices.append(i1); indices.append(i3)
			indices.append(i0); indices.append(i3); indices.append(i2)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var am: ArrayMesh = ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_shared_mesh = am
	return _shared_mesh


static func clear_shared_mesh() -> void:
	_shared_mesh = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	offset_transform_enabled = true
	pivot_offset_ratio = Vector2(0.5, 0.85)
	_rng.seed = 417
	_build_overlays()


func get_sprite_texture() -> Texture2D:
	return _sprite_tex


func get_mesh_global_rect() -> Rect2:
	if _mesh_view != null:
		return Rect2(_mesh_view.global_position, _mesh_view.size)
	return get_global_rect()


func _strip_h() -> float:
	return FOOT_PAD if hud_hidden else HUD_STRIP_H


func is_dying() -> bool:
	return _dying


## Click/hover hit box of the character art in the parent (stage) space: central body of the sprite.
func get_hit_rect_local() -> Rect2:
	var foot_y: float = size.y - _strip_h()
	if _mesh_view == null or _mesh_view.size.x <= 0.0:
		return Rect2(position + Vector2(size.x * 0.2, 0.0), Vector2(size.x * 0.6, foot_y))
	var mw: float = _mesh_view.size.x
	var top: float = _mesh_view.position.y + _mesh_view.size.y * 0.06
	return Rect2(position + Vector2(_mesh_view.position.x + mw * 0.18, top), Vector2(mw * 0.64, maxf(8.0, foot_y - top)))


## Occlusion fade used when a unit behind this one is hovered (alpha 1.0 = fully visible).
func set_occlusion_fade(alpha: float) -> void:
	var a: float = clampf(alpha, 0.0, 1.0)
	if is_equal_approx(a, _occlusion_alpha):
		return
	_occlusion_alpha = a
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	if _mesh_view == null:
		return
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		_mesh_view.modulate.a = a
		self_modulate.a = a
		return
	_fade_tween = create_tween()
	_fade_tween.set_ignore_time_scale(true)
	_fade_tween.set_parallel(true)
	_fade_tween.tween_property(_mesh_view, "modulate:a", a, 0.14)
	_fade_tween.tween_property(self, "self_modulate:a", a, 0.14)


func get_occlusion_alpha() -> float:
	return _occlusion_alpha


func set_acting_highlight(active: bool) -> void:
	_acting_highlight = active
	queue_redraw()


func set_hover_highlight(active: bool) -> void:
	if _hover_highlight == active:
		return
	_hover_highlight = active
	if _sprite_mat != null:
		_sprite_mat.set_shader_parameter("hover_amount", 1.0 if active else 0.0)
	if not active:
		offset_transform_scale = Vector2.ONE
	queue_redraw()


func is_hover_highlighted() -> bool:
	return _hover_highlight


func set_shield_preview(new_shield: int) -> void:
	_shield = maxi(0, new_shield)
	if _bot_panel != null:
		_bot_panel.queue_redraw()
	queue_redraw()


static func range_pattern_cn(pattern: String) -> String:
	match pattern:
		"front_1":
			return "前方 1 格（2D 射程）"
		"front_2":
			return "前方 2 格内（2D 射程）"
		"front_3":
			return "前方 3 格内（2D 射程）"
		"line_left":
			return "本排直线贯穿（遇障碍停）"
		"global_player":
			return "锁定玩家所在格"
		"player_and_adj":
			return "玩家格 + 四周相邻格"
		"locked_tiles":
			return "已标定的落点格"
		"tiles_0_1_2":
			return "玩家所在排的我方 3 格"
		"tiles_0_1_2_3":
			return "玩家所在排的前 4 格"
		"row":
			return "自身所在整排"
		"player_row":
			return "玩家所在整排"
		"player_col":
			return "玩家所在整列"
		"all":
			return "全场 18 格"
	return "无（自身行动）"


func get_tooltip_data(state: BattleState) -> Dictionary:
	if state == null:
		return {}
	if entity_kind == "player":
		var pxy: Vector2i = Vector2i(state.tile_x(state.player_tile), state.tile_y(state.player_tile))
		var p_sts: Array[String] = []
		for sk: Variant in state.player_statuses.keys():
			p_sts.append(UiTheme.status_cn(str(sk), state.player_statuses[sk] as Dictionary))
		return {
			"title": "417 · %s" % UiTheme.element_cn(_element),
			"color": UiTheme.element_color(_element),
			"body": "生命 %d/%d  ·  护盾 %d%s\n过载 %d%%  ·  闪避 %d\n站位 (%d, %d) · %s\n相变：%s%s\n状态：%s" % [
				_hp, _max_hp, _shield,
				" (禁盾)" if state.shield_blocked_until_turn_start else "",
				int(floor(float(state.overload) / 100.0)), _dodge,
				pxy.x, pxy.y, ["后排", "中排", "前排"][clampi(pxy.y, 0, 2)],
				UiTheme.phase_bonus_cn(state.active_phase_bonus),
				(" · 元素锁定 %dT" % state.element_lock_turns) if state.element_lock_turns > 0 else "",
				"、".join(p_sts) if not p_sts.is_empty() else "无",
			],
		}
	if entity_kind == "obstacle":
		var odef: Dictionary = state.gd.get_obstacle(unit_def_id)
		var o_ref: Dictionary = state.get_obstacle_by_uid(uid)
		var ot: int = int(o_ref.get("tile", current_tile))
		return {
			"title": str(odef.get("name", unit_def_id)),
			"color": UiTheme.COL_GOLD,
			"body": "耐久 %d/%d\n站位 (%d, %d)\n%s" % [_hp, _max_hp, state.tile_x(ot), state.tile_y(ot), str(odef.get("desc", ""))],
		}
	var e: Dictionary = state.get_enemy_by_uid(uid)
	if e.is_empty():
		return {}
	var edef: Dictionary = state.gd.get_enemy(unit_def_id)
	var acts: Array = edef.get("actions", []) as Array
	var intent_line: String = "待机"
	var range_line: String = "攻击范围：无"
	var ff_line: String = "误伤友军：否"
	if not acts.is_empty():
		var act: Dictionary = acts[int(e.get("action_index", 0)) % acts.size()] as Dictionary
		if bool(e.get("planned_pursuit", false)):
			var p_steps: int = int(e.get("planned_pursuit_steps", 1))
			var p_sh: int = int(e.get("planned_pursuit_shield", 0))
			var p_dest: int = int(e.get("planned_pursuit_dest", -1))
			intent_line = "下回合：前压追击（前移 %d 格%s）" % [p_steps, (" +%d 盾" % p_sh) if p_sh > 0 else ""]
			range_line = "追击落点：(%d, %d) · 下回合近身攻击" % [state.tile_x(p_dest), state.tile_y(p_dest)] if p_dest >= 0 else "攻击范围：前压追击"
			ff_line = "误伤友军：否"
		else:
			intent_line = "下回合：%s" % str(act.get("name", "行动"))
			var admg: int = int(roundf(float(act.get("damage", 0))))
			if admg > 0:
				admg = int(floor(float(admg * state.enemy_dmg_mult_pct) / 100.0))
				if (e.get("statuses", {}) as Dictionary).has("weaken"):
					admg = int(floor(float(admg * 70) / 100.0))
				if state.in_overdrive:
					admg = int(floor(float(admg * 200) / 100.0))
				intent_line += "（%d 伤）" % admg
			var ash: int = int(roundf(float(act.get("self_shield", 0))))
			if ash > 0:
				intent_line += "（+%d 盾）" % ash
			var pattern: String = str(act.get("range_pattern", "self"))
			var hit_tiles: Array[int] = GridSystem.compute_enemy_intent_tiles(state, e, act)
			range_line = "攻击范围：%s" % range_pattern_cn(pattern)
			if not hit_tiles.is_empty():
				range_line += " · %d 格%s" % [hit_tiles.size(), "（命中玩家！）" if hit_tiles.has(state.player_tile) else ""]
			ff_line = "误伤友军：%s" % ("是" if bool(act.get("friendly_fire", false)) else "否")
	var etile: int = int(e.get("tile", 0))
	var pos_line: String = "站位 (%d, %d) · %s%s" % [
		state.tile_x(etile), state.tile_y(etile), ["后排", "中排", "前排"][clampi(state.tile_y(etile), 0, 2)],
		" · 占 %d 格" % size_tiles if size_tiles > 1 else "",
	]
	var lines: Array[String] = [
		"生命 %d/%d  ·  护盾 %d" % [_hp, _max_hp, _shield],
		intent_line,
		range_line,
		ff_line,
		pos_line,
	]
	lines.append("弱点：%s   抗性：%s" % [
		UiTheme.element_cn(_weak_el) if _weak_el != "" else "无",
		UiTheme.element_cn(_resist_el) if _resist_el != "" else "无",
	])
	if _burn_turns > 0:
		lines.append("点燃：每回合 %d 伤（剩 %dT）" % [_burn_val, _burn_turns])
	if _weaken:
		lines.append("虚弱：造成伤害 -30%")
	if _collapse_stacks > 0:
		lines.append("坍缩×%d：下次重力/真伤 +%d%%" % [_collapse_stacks, _collapse_stacks * 20])
	return {
		"title": str(e.get("name", unit_def_id)),
		"color": UiTheme.COL_DANGER,
		"body": "\n".join(lines),
	}


func _build_overlays() -> void:
	# Subdivided 24x32 animated living character mesh layer
	_mesh_view = Control.new()
	_mesh_view.name = "LivingMeshView"
	_mesh_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mesh_view.draw.connect(_draw_living_mesh)
	var sh: Shader = load("res://src/shaders/unit_living.gdshader") as Shader
	if sh != null:
		_sprite_mat = ShaderMaterial.new()
		_sprite_mat.shader = sh
		_mesh_view.material = _sprite_mat
	add_child(_mesh_view)

	# Overhead Slay-the-Spire diamond Intent Crest (commercial mipmapped intent icon!)
	_intent_crest = Control.new()
	_intent_crest.name = "IntentCrest"
	_intent_crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intent_crest.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_intent_crest.z_index = 2
	_intent_crest.visible = false
	_intent_crest.draw.connect(_draw_intent_crest)
	add_child(_intent_crest)

	# Clean sculpted under-foot Health Bar & Shield Crest strip
	_bot_panel = Control.new()
	_bot_panel.name = "BottomInfo"
	_bot_panel.z_index = 1
	_bot_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bot_panel.draw.connect(_draw_bot_hud)
	add_child(_bot_panel)

	_name_lbl = Label.new()
	_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_lbl.clip_text = true
	_name_lbl.add_theme_font_size_override("font_size", 10)
	_name_lbl.add_theme_color_override("font_outline_color", Color("#05070A"))
	_name_lbl.add_theme_constant_override("outline_size", 3)
	_bot_panel.add_child(_name_lbl)

	var hp_holder: Control = Control.new()
	hp_holder.name = "HpBarHolder"
	hp_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_holder.position = Vector2(12.0, 14.0)
	hp_holder.size = Vector2(120.0, 13.0)
	_bot_panel.add_child(hp_holder)

	_hp_trail_bar = ProgressBar.new()
	_hp_trail_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_trail_bar.show_percentage = false
	_hp_trail_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hp_trail_bar.add_theme_stylebox_override("background", UiTheme.make_box(Color("#080A0F"), Color("#5C4A34"), 1, 3, 0, 0))
	_hp_trail_bar.add_theme_stylebox_override("fill", UiTheme.make_box(Color("#FFF1C9"), Color("#FFF1C9"), 0, 3, 0, 0))
	hp_holder.add_child(_hp_trail_bar)

	_hp_bar = ProgressBar.new()
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bar.show_percentage = false
	_hp_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hp_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	hp_holder.add_child(_hp_bar)

	_hp_num_lbl = Label.new()
	_hp_num_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_num_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hp_num_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hp_num_lbl.add_theme_font_size_override("font_size", 9)
	_hp_num_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
	_hp_num_lbl.add_theme_color_override("font_outline_color", Color("#05070A"))
	_hp_num_lbl.add_theme_constant_override("outline_size", 3)
	hp_holder.add_child(_hp_num_lbl)

	# Shield crest drawn as child Control ABOVE HpBarHolder so it NEVER gets occluded by HP bar fill!
	_shield_badge = Control.new()
	_shield_badge.name = "ShieldBadge"
	_shield_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shield_badge.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_shield_badge.z_index = 2
	_shield_badge.size = Vector2(28.0, 26.0)
	_shield_badge.visible = false
	_shield_badge.draw.connect(_draw_shield_badge)
	_bot_panel.add_child(_shield_badge)

	_status_strip = Control.new()
	_status_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_strip.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_status_strip.draw.connect(_draw_status_gems)
	_bot_panel.add_child(_status_strip)


func _layout_children() -> void:
	if _mesh_view == null or _bot_panel == null:
		return
	var foot_y: float = size.y - _strip_h()
	var avail_h: float = maxf(48.0, foot_y - 22.0)
	var avail_w: float = maxf(48.0, size.x + 28.0)

	# Aspect-correct fit anchored squarely onto foot_y
	var draw_h: float = avail_h
	var draw_w: float = draw_h * _sprite_aspect
	if draw_w > avail_w:
		draw_w = avail_w
		draw_h = draw_w / maxf(0.15, _sprite_aspect)
	# Clamp mesh box horizontally so UnitToken stays strictly neat on screen
	var mx: float = clampf((size.x - draw_w) * 0.5, 0.0, maxf(0.0, size.x - draw_w))
	var my: float = maxf(0.0, foot_y - draw_h * _foot_norm)
	if draw_w > size.x:
		mx = (size.x - draw_w) * 0.5
		if global_position.x + mx < 2.0:
			mx = 2.0 - global_position.x
	_mesh_view.position = Vector2(clampf(mx, 0.0, maxf(0.0, size.x - 10.0)), my)
	_mesh_view.size = Vector2(minf(draw_w, size.x), minf(draw_h, maxf(24.0, foot_y - my + 6.0)))
	if _sprite_mat != null:
		_sprite_mat.set_shader_parameter("sprite_size", _mesh_view.size)

	# Position under-foot compact HP bar strip cleanly below feet
	_bot_panel.position = Vector2(0.0, foot_y + 2.0)
	_bot_panel.size = Vector2(size.x, HUD_STRIP_H - 2.0)
	_bot_panel.visible = not hud_hidden and not _dying
	if _name_lbl != null:
		_name_lbl.position = Vector2(4.0, 0.0)
		_name_lbl.size = Vector2(maxf(20.0, size.x - 8.0), 14.0)
	var hp_holder: Control = _bot_panel.get_node_or_null("HpBarHolder") as Control
	if hp_holder != null:
		# Reserve 15px left space so overlapping Heater Shield crest NEVER clips outside UnitToken!
		var left_pad: float = 18.0
		var bar_w: float = maxf(68.0, minf(size.x - left_pad - 8.0, 152.0))
		hp_holder.position = Vector2((size.x - bar_w) * 0.5 + 4.0, 14.0)
		hp_holder.size = Vector2(bar_w, 13.0)
		if _shield_badge != null:
			_shield_badge.position = Vector2(maxf(0.0, hp_holder.position.x - 14.0), hp_holder.position.y - 6.5)
			_shield_badge.size = Vector2(28.0, 26.0)
			_shield_badge.queue_redraw()
	if _status_strip != null:
		_status_strip.position = Vector2(0.0, 29.0)
		_status_strip.size = Vector2(size.x, 16.0)

	# Overhead Intent Crest sits gracefully right above unit head
	if _intent_crest != null:
		var cw: float = 92.0
		var ch: float = 34.0
		var head_y: float = maxf(0.0, my - ch * 0.72)
		_intent_crest.position = Vector2((size.x - cw) * 0.5, head_y)
		_intent_crest.size = Vector2(cw, ch)

	_mesh_view.queue_redraw()
	_bot_panel.queue_redraw()
	_status_strip.queue_redraw()
	_intent_crest.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_children()


func _profile_for_unit() -> int:
	if entity_kind == "player":
		return 0
	if entity_kind == "obstacle":
		return 4
	match unit_def_id:
		"boss_arbiter":
			return 3
		"boss_smelter", "boss_sweeper", "steam_walker", "mortar_unit", "hound_unit":
			return 2
		_:
			return 1


func set_environment_context(wind_str: float, rim_col: Color, rim_dir: float, bounce_col: Color) -> void:
	_wind_strength = wind_str
	if _sprite_mat != null:
		_sprite_mat.set_shader_parameter("wind_strength", wind_str)
		_sprite_mat.set_shader_parameter("zone_rim_color", rim_col)
		_sprite_mat.set_shader_parameter("zone_rim_dir", rim_dir)
		_sprite_mat.set_shader_parameter("zone_bounce_color", bounce_col)


func _update_hp_bars(new_hp: int, new_max: int, fill_col: Color) -> void:
	var prev_hp: float = _hp_bar.value
	_hp_bar.max_value = float(new_max)
	_hp_trail_bar.max_value = float(new_max)
	_hp_bar.value = float(new_hp)
	_hp_bar.add_theme_stylebox_override("fill", UiTheme.make_box(fill_col, fill_col.lightened(0.25), 0, 3, 0, 0))
	_hp_num_lbl.text = "%d / %d" % [new_hp, new_max]
	if DisplayServer.get_name() == "headless" or float(new_hp) >= prev_hp or prev_hp <= 0.0:
		_hp_trail_bar.value = float(new_hp)
	else:
		if _trail_tween != null and _trail_tween.is_valid():
			_trail_tween.kill()
		_trail_tween = create_tween()
		_trail_tween.set_ignore_time_scale(true)
		_trail_tween.tween_interval(0.18)
		_trail_tween.tween_property(_hp_trail_bar, "value", float(new_hp), 0.44).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _apply_sprite(kind: String, def_id: String) -> void:
	_sprite_tex = ArtRegistry.get_unit_texture(kind, def_id)
	var meta: Dictionary = ArtRegistry.get_unit_meta(kind, def_id)
	_sprite_aspect = float(meta.get("aspect", 0.78))
	_foot_norm = float(meta.get("foot_row_norm", 0.992))
	if _sprite_mat != null:
		_sprite_mat.set_shader_parameter("anim_profile", _profile_for_unit())
		_sprite_mat.set_shader_parameter("anim_phase", _anim_phase)
	_layout_children()


func sync_player(state: BattleState) -> void:
	entity_kind = "player"
	uid = 0
	unit_def_id = state.starter_core_id
	size_tiles = 1
	current_tile = state.player_tile
	_hp = state.player_hp
	_max_hp = maxi(1, state.player_max_hp)
	_shield = state.player_shield
	_dodge = state.player_dodge
	_element = state.current_element
	_weak_el = ""
	_resist_el = ""
	_burn_turns = 0
	_weaken = false
	_collapse_stacks = 0
	_in_overdrive = state.in_overdrive
	_is_burning = false
	_intent_kind = ""
	_intent_crest.visible = false
	_anim_phase = 0.0

	_name_lbl.text = "417"
	_name_lbl.add_theme_color_override("font_color", UiTheme.element_color(_element).lerp(Color.WHITE, 0.25))
	_update_hp_bars(_hp, _max_hp, Color("#2EA075"))

	_apply_sprite("player", "417")
	if _sprite_mat != null:
		_sprite_mat.set_shader_parameter("element_color", UiTheme.element_color(_element))
		_sprite_mat.set_shader_parameter("overdrive_amount", 1.0 if _in_overdrive else 0.0)
		_sprite_mat.set_shader_parameter("burn_amount", 0.0)
		# Shield now reads as a foot halo (drawn in _draw); keep the body art clean.
		_sprite_mat.set_shader_parameter("shield_amount", 0.0)
	_bot_panel.queue_redraw()
	_status_strip.queue_redraw()
	queue_redraw()


func sync_enemy(state: BattleState, e: Dictionary) -> void:
	entity_kind = "enemy"
	uid = int(e.get("uid", -1))
	unit_def_id = str(e.get("enemy_id", ""))
	size_tiles = int(e.get("size_tiles", 1))
	current_tile = int(e.get("tile", 0))
	_hp = int(e.get("hp", 0))
	_max_hp = maxi(1, int(e.get("max_hp", 1)))
	_shield = int(e.get("shield", 0))
	_dodge = 0
	_in_overdrive = false
	_weak_el = str(e.get("weak", ""))
	_resist_el = str(e.get("resist", ""))
	var sts: Dictionary = e.get("statuses", {}) as Dictionary
	_is_burning = sts.has("burn")
	_burn_val = int((sts["burn"] as Dictionary).get("value", 0)) if _is_burning else 0
	_burn_turns = int((sts["burn"] as Dictionary).get("turns", 0)) if _is_burning else 0
	_weaken = sts.has("weaken")
	_collapse_stacks = int((sts["collapse"] as Dictionary).get("value", 0)) if sts.has("collapse") else 0
	_anim_phase = float(uid) * 1.37

	_name_lbl.text = str(e.get("name", unit_def_id))
	_name_lbl.add_theme_color_override("font_color", Color("#F7E6D8"))
	_update_hp_bars(_hp, _max_hp, UiTheme.COL_DANGER)

	var edef: Dictionary = state.gd.get_enemy(unit_def_id)
	var acts: Array = edef.get("actions", []) as Array
	if not acts.is_empty():
		if bool(e.get("planned_pursuit", false)):
			_intent_kind = "pursuit"
			_intent_value = "追%d" % int(e.get("planned_pursuit_steps", 1))
			_intent_col = UiTheme.COL_GOLD
		else:
			var act: Dictionary = acts[int(e.get("action_index", 0)) % acts.size()] as Dictionary
			var admg: int = int(roundf(float(act.get("damage", 0))))
			var ash: int = int(roundf(float(act.get("self_shield", 0))))
			var places_hazard: bool = (str(act.get("place_tile", "")) != "" or str(act.get("tile_id", "")) != "")
			if admg > 0:
				admg = int(floor(float(admg * state.enemy_dmg_mult_pct) / 100.0))
				if _weaken:
					admg = int(floor(float(admg * 70) / 100.0))
				if state.in_overdrive:
					admg = int(floor(float(admg * 200) / 100.0))
				_intent_kind = "hazard" if (bool(act.get("friendly_fire", false)) or places_hazard) else "attack"
				_intent_value = str(admg)
				_intent_col = Color("#FF5A52")
			elif ash > 0:
				_intent_kind = "defend"
				_intent_value = "+%d" % ash
				_intent_col = UiTheme.COL_KINETIC
			elif places_hazard:
				_intent_kind = "hazard"
				_intent_value = str(act.get("name", "危")).left(2)
				_intent_col = Color("#F59E0B")
			else:
				_intent_kind = "special"
				_intent_value = str(act.get("name", "技")).left(2)
				_intent_col = UiTheme.COL_GOLD
		_intent_crest.visible = not hud_hidden
	else:
		_intent_kind = ""
		_intent_crest.visible = false

	_apply_sprite("enemy", unit_def_id)
	if _sprite_mat != null:
		_sprite_mat.set_shader_parameter("element_color", _intent_col)
		_sprite_mat.set_shader_parameter("overdrive_amount", 0.0)
		_sprite_mat.set_shader_parameter("burn_amount", 0.90 if _is_burning else 0.0)
		_sprite_mat.set_shader_parameter("shield_amount", 0.0)
	_intent_crest.queue_redraw()
	_bot_panel.queue_redraw()
	_status_strip.queue_redraw()
	queue_redraw()


func sync_obstacle(state: BattleState, o: Dictionary) -> void:
	entity_kind = "obstacle"
	uid = int(o.get("uid", -1))
	unit_def_id = str(o.get("obstacle_id", ""))
	size_tiles = 1
	current_tile = int(o.get("tile", 0))
	var odef: Dictionary = state.gd.get_obstacle(unit_def_id)
	_hp = int(o.get("hp", 0))
	_max_hp = maxi(1, int(roundf(float(odef.get("hp", 400)))))
	_shield = 0
	_dodge = 0
	_weak_el = ""
	_resist_el = ""
	_burn_turns = 0
	_weaken = false
	_collapse_stacks = 0
	_in_overdrive = false
	_is_burning = false
	_intent_kind = ""
	_intent_crest.visible = false
	_anim_phase = float(uid) * 0.8

	_name_lbl.text = str(odef.get("name", unit_def_id))
	_name_lbl.add_theme_color_override("font_color", Color("#FCD34D"))
	_update_hp_bars(_hp, _max_hp, Color("#D97706"))
	_apply_sprite("obstacle", unit_def_id)
	if _sprite_mat != null:
		_sprite_mat.set_shader_parameter("overdrive_amount", 0.0)
		_sprite_mat.set_shader_parameter("burn_amount", 0.0)
		_sprite_mat.set_shader_parameter("shield_amount", 0.0)
	_bot_panel.queue_redraw()
	_status_strip.queue_redraw()
	queue_redraw()


func tween_to_rect(target_rect: Rect2, duration: float = 0.18) -> void:
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	if duration <= 0.0 or not is_inside_tree() or DisplayServer.get_name() == "headless":
		position = target_rect.position
		size = target_rect.size
		_layout_children()
		return
	_move_tween = create_tween()
	_move_tween.set_ignore_time_scale(true)
	_move_tween.set_parallel(true)
	_move_tween.tween_property(self, "position", target_rect.position, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_move_tween.tween_property(self, "size", target_rect.size, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func play_hit_react(heavy: bool = false, flash_col: Color = Color(1.65, 1.52, 1.30), knock_dir: float = 1.0) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	if _react_tween != null and _react_tween.is_valid():
		_react_tween.kill()
	_hit_recoil = 1.0 if heavy else 0.65
	_squash_vec = Vector2(1.24, 0.78) if heavy else Vector2(1.13, 0.88)
	_push_shader_action()
	var kb_px: float = (22.0 if heavy else 11.0) * knock_dir
	_react_tween = create_tween()
	_react_tween.set_ignore_time_scale(true)
	_react_tween.set_parallel(true)
	_react_tween.tween_property(self, "offset_transform_position", Vector2(kb_px, -3.0 if heavy else 0.0), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_react_tween.chain().tween_property(self, "offset_transform_position", Vector2.ZERO, 0.22 if heavy else 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_react_tween.tween_callback(func() -> void:
		if not _acting_highlight:
			z_index = base_z_index
	)
	_react_tween.tween_method(func(v: float) -> void:
		_hit_recoil = v
		_push_shader_action()
	, _hit_recoil, 0.0, 0.30 if heavy else 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_react_tween.tween_method(func(v: Vector2) -> void:
		_squash_vec = v
		_push_shader_action()
	, _squash_vec, Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# Micro horizontal rattle on under-foot HP bar
	if _bot_panel != null:
		if _hp_shake_tween != null and _hp_shake_tween.is_valid():
			_hp_shake_tween.kill()
		var base_bx: float = 0.0
		_hp_shake_tween = create_tween()
		_hp_shake_tween.set_ignore_time_scale(true)
		_hp_shake_tween.tween_property(_bot_panel, "position:x", base_bx + (5.0 if heavy else 3.0) * knock_dir, 0.035)
		_hp_shake_tween.tween_property(_bot_panel, "position:x", base_bx - 3.0 * knock_dir, 0.04)
		_hp_shake_tween.tween_property(_bot_panel, "position:x", base_bx, 0.05)

	if _sprite_mat != null:
		if _flash_tween != null and _flash_tween.is_valid():
			_flash_tween.kill()
		_sprite_mat.set_shader_parameter("flash_color", flash_col)
		_sprite_mat.set_shader_parameter("flash_amount", 0.92 if heavy else 0.78)
		_flash_tween = create_tween()
		_flash_tween.set_ignore_time_scale(true)
		_flash_tween.tween_property(_sprite_mat, "shader_parameter/flash_amount", 0.0, 0.20 if heavy else 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func play_shield_block() -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	if _sprite_mat != null:
		if _shield_tween != null and _shield_tween.is_valid():
			_shield_tween.kill()
		_sprite_mat.set_shader_parameter("shield_hit_pulse", 1.0)
		_shield_tween = create_tween()
		_shield_tween.set_ignore_time_scale(true)
		_shield_tween.tween_property(_sprite_mat, "shader_parameter/shield_hit_pulse", 0.0, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if _shield_badge != null:
		_shield_badge.pivot_offset_ratio = Vector2(0.5, 0.5)
		_shield_badge.scale = Vector2(1.48, 1.48)
		var tw: Tween = create_tween()
		tw.set_ignore_time_scale(true)
		tw.tween_property(_shield_badge, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func play_shield_break() -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	play_hit_react(true, Color(0.75, 1.55, 2.0), -1.0 if entity_kind == "player" else 1.0)
	if _sprite_mat != null:
		_sprite_mat.set_shader_parameter("shield_hit_pulse", 1.0)
		var tw: Tween = create_tween()
		tw.set_ignore_time_scale(true)
		tw.tween_property(_sprite_mat, "shader_parameter/shield_hit_pulse", 0.0, 0.28)


func play_dodge_evade() -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	if _lunge_tween != null and _lunge_tween.is_valid():
		_lunge_tween.kill()
	_lunge_tween = create_tween()
	_lunge_tween.set_ignore_time_scale(true)
	_lunge_tween.set_parallel(true)
	_lunge_tween.tween_property(self, "offset_transform_position", Vector2(-34.0, -4.0), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_lunge_tween.tween_property(self, "modulate:a", 0.35, 0.08)
	_lunge_tween.chain().set_parallel(true)
	_lunge_tween.tween_property(self, "offset_transform_position", Vector2.ZERO, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_lunge_tween.tween_property(self, "modulate:a", 1.0, 0.18)


func play_windup_telegraph(dir_x: float, vfx: VfxLayer = null) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	if vfx != null:
		var mr: Rect2 = get_mesh_global_rect()
		vfx.spawn_telegraph_glint(mr.position + Vector2(mr.size.x * 0.45, mr.size.y * 0.26), Color(1.9, 0.30, 0.22))
	if _lunge_tween != null and _lunge_tween.is_valid():
		_lunge_tween.kill()
	_lunge_tween = create_tween()
	_lunge_tween.set_ignore_time_scale(true)
	_lunge_tween.tween_method(func(v: float) -> void:
		_lunge_lean = v
		_squash_vec = Vector2(1.10, 0.90)
		_push_shader_action()
	, 0.0, -dir_x * 0.55, 0.10)
	_lunge_tween.tween_callback(func() -> void: play_lunge(dir_x, vfx))


func play_entry_dash(from_dx: float, is_boss_drop: bool, delay_s: float, vfx: VfxLayer = null, juice: ArenaJuice = null, sfx: SfxSynth = null) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	if _entry_tween != null and _entry_tween.is_valid():
		_entry_tween.kill()
	if is_boss_drop:
		offset_transform_position = Vector2(0.0, -135.0)
		modulate.a = 0.0
		_entry_tween = create_tween()
		_entry_tween.set_ignore_time_scale(true)
		if delay_s > 0.0:
			_entry_tween.tween_interval(delay_s)
		_entry_tween.set_parallel(true)
		_entry_tween.tween_property(self, "offset_transform_position", Vector2.ZERO, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_entry_tween.tween_property(self, "modulate:a", 1.0, 0.10)
		_entry_tween.chain().tween_callback(func() -> void:
			_squash_vec = Vector2(1.28, 0.74)
			_push_shader_action()
			var mr: Rect2 = get_mesh_global_rect()
			var foot_g: Vector2 = Vector2(mr.position.x + mr.size.x * 0.5, mr.end.y)
			if vfx != null:
				vfx.spawn_ring(foot_g, 132.0, UiTheme.COL_GOLD, 0.42)
				vfx.spawn_dust_puff(foot_g, 0.0, 9)
			if juice != null:
				juice.add_trauma(0.62)
				juice.punch_zoom(0.036, 0.28)
			if sfx != null:
				sfx.play("heavy_hit", -4.0, 0.78)
		)
		_entry_tween.tween_method(func(v: Vector2) -> void:
			_squash_vec = v
			_push_shader_action()
		, Vector2(1.28, 0.74), Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		offset_transform_position = Vector2(from_dx, -8.0)
		modulate.a = 0.0
		var ghost_col: Color = UiTheme.element_color(_element) if entity_kind == "player" else UiTheme.COL_DANGER
		_entry_tween = create_tween()
		_entry_tween.set_ignore_time_scale(true)
		if delay_s > 0.0:
			_entry_tween.tween_interval(delay_s)
		_entry_tween.tween_callback(func() -> void:
			if vfx != null and _sprite_tex != null and entity_kind == "player":
				var mr: Rect2 = get_mesh_global_rect()
				for gi: int in range(3):
					var gr: Rect2 = Rect2(mr.position + Vector2(from_dx * (0.35 + float(gi) * 0.22), 0.0), mr.size)
					vfx.spawn_afterimage(_sprite_tex, gr, ghost_col, 0.26 + float(gi) * 0.05)
		)
		_entry_tween.set_parallel(true)
		_entry_tween.tween_property(self, "offset_transform_position", Vector2.ZERO, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_entry_tween.tween_property(self, "modulate:a", 1.0, 0.12)
		_entry_tween.chain().tween_callback(func() -> void:
			var mr2: Rect2 = get_mesh_global_rect()
			if vfx != null:
				vfx.spawn_dust_puff(Vector2(mr2.position.x + mr2.size.x * 0.5, mr2.end.y), -signf(from_dx), 5)
		)


func play_lunge(dir_x: float, vfx: VfxLayer = null) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	if _lunge_tween != null and _lunge_tween.is_valid():
		_lunge_tween.kill()
	var after_col: Color = UiTheme.COL_OVERDRIVE if _in_overdrive else (UiTheme.element_color(_element) if entity_kind == "player" else UiTheme.COL_DANGER)
	_lunge_tween = create_tween()
	_lunge_tween.set_ignore_time_scale(true)
	# Anticipation crouch
	_lunge_tween.tween_method(func(v: float) -> void:
		_lunge_lean = v
		_squash_vec = Vector2(1.0 + absf(v) * 0.25, 1.0 - absf(v) * 0.20)
		_push_shader_action()
	, 0.0, -dir_x * 0.45, 0.06)
	# Explosive forward dash + spawn ghost afterimages!
	_lunge_tween.tween_callback(func() -> void:
		if vfx != null and _sprite_tex != null:
			var base_r: Rect2 = get_mesh_global_rect()
			for gi: int in range(3):
				var gr: Rect2 = Rect2(base_r.position + Vector2(dir_x * float(gi) * 14.0, 0.0), base_r.size)
				vfx.spawn_afterimage(_sprite_tex, gr, after_col, 0.24 + float(gi) * 0.05)
	)
	_lunge_tween.set_parallel(true)
	_lunge_tween.tween_property(self, "offset_transform_position", Vector2(dir_x * 46.0, -6.0), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_lunge_tween.tween_method(func(v: float) -> void:
		_lunge_lean = v
		_squash_vec = Vector2(1.08, 0.94)
		_push_shader_action()
	, -dir_x * 0.45, dir_x * 0.95, 0.08)
	_lunge_tween.chain().tween_interval(0.06)
	_lunge_tween.chain().set_parallel(true)
	_lunge_tween.tween_property(self, "offset_transform_position", Vector2.ZERO, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_lunge_tween.tween_method(func(v: float) -> void:
		_lunge_lean = v
		_squash_vec = Vector2.ONE
		_push_shader_action()
	, dir_x * 0.95, 0.0, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_lunge_tween.chain().tween_callback(func() -> void:
		if not _acting_highlight:
			z_index = base_z_index
	)


func _push_shader_action() -> void:
	if _sprite_mat != null:
		_sprite_mat.set_shader_parameter("lunge_lean", _lunge_lean)
		_sprite_mat.set_shader_parameter("squash_stretch", _squash_vec)
		_sprite_mat.set_shader_parameter("hit_recoil", _hit_recoil)


func play_death_pop(is_boss: bool = false, vfx: VfxLayer = null) -> void:
	if _dying:
		return
	_dying = true
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		queue_free()
		return
	if _react_tween != null and _react_tween.is_valid():
		_react_tween.kill()
	if _intent_crest != null:
		_intent_crest.visible = false
	if _bot_panel != null:
		_bot_panel.visible = false
	var mr: Rect2 = get_mesh_global_rect()
	if vfx != null:
		vfx.spawn_death_shatter(mr.get_center(), UiTheme.COL_THERMAL, is_boss)
	if _sprite_mat != null:
		_sprite_mat.set_shader_parameter("flash_color", Color(2.0, 1.55, 0.65))
		_sprite_mat.set_shader_parameter("flash_amount", 0.90)
		# Seed the param so Tween can resolve "shader_parameter/dissolve_amount" (unset params are invalid tween targets)
		_sprite_mat.set_shader_parameter("dissolve_amount", 0.0)
	var dur: float = 0.72 if is_boss else 0.48
	_dissolve_tween = create_tween()
	_dissolve_tween.set_ignore_time_scale(true)
	_dissolve_tween.set_parallel(true)
	if _sprite_mat != null:
		_dissolve_tween.tween_property(_sprite_mat, "shader_parameter/flash_amount", 0.0, 0.18)
		_dissolve_tween.tween_property(_sprite_mat, "shader_parameter/dissolve_amount", 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		_dissolve_tween.tween_property(self, "modulate:a", 0.0, dur)
	_dissolve_tween.tween_property(self, "offset_transform_position:y", -18.0, dur)
	_dissolve_tween.chain().tween_callback(queue_free)


func set_dissolve_preview(amount: float) -> void:
	if _sprite_mat != null:
		_sprite_mat.set_shader_parameter("dissolve_amount", clampf(amount, 0.0, 1.0))


func _spawn_aura_mote() -> void:
	var has_smoke: bool = (unit_def_id in ["boss_smelter", "steam_walker", "boss_sweeper"])
	var is_hero: bool = (entity_kind == "player")
	if not is_hero and not has_smoke and not _is_burning:
		return
	var cap: int = 18 if (is_hero and _in_overdrive) else (12 if (is_hero or has_smoke or _is_burning) else 0)
	if _aura_particles.size() >= cap:
		return
	var foot_y: float = size.y - _strip_h()
	var px: float = size.x * _rng.randf_range(0.24, 0.76)
	var py: float = foot_y - _rng.randf_range(24.0, maxf(60.0, foot_y * 0.65))
	var col: Color = UiTheme.element_color(_element)
	var is_smoke: bool = false
	if has_smoke and not _is_burning:
		py = foot_y - maxf(90.0, foot_y * 0.72)
		if _rng.randf() < 0.65:
			col = Color(0.28, 0.25, 0.24, 0.42)
			is_smoke = true
		else:
			col = Color(1.65, 0.68, 0.22, 0.85)
	elif _is_burning:
		col = Color(1.75, 0.54, 0.14, 0.90)
	elif is_hero and _in_overdrive:
		col = Color(1.75, 0.30, 0.14, 0.92) if _rng.randf() < 0.6 else Color(1.85, 0.96, 0.28, 0.92)
	elif is_hero and _element == "thermal":
		col = Color(1.65, 0.66, 0.24, 0.85)
	elif is_hero and _element == "gravity":
		col = Color(1.18, 0.72, 1.85, 0.85)
	elif is_hero and _element == "kinetic":
		col = Color(0.55, 1.25, 1.75, 0.85)
	_aura_particles.append({
		"p": Vector2(px, py),
		"v": Vector2(_rng.randf_range(-16.0, 16.0) + _wind_strength * 14.0, -_rng.randf_range(34.0, 72.0)),
		"t": 0.0,
		"dur": _rng.randf_range(0.65, 1.35),
		"sz": _rng.randf_range(5.0, 10.0) if is_smoke else _rng.randf_range(1.8, 3.6),
		"col": col,
		"smoke": is_smoke,
	})


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_anim_t += delta
	if _hover_highlight and not _dying:
		var hs: float = 1.022 + 0.014 * sin(_anim_t * 4.8 + _anim_phase)
		offset_transform_scale = Vector2(hs, hs)
	elif offset_transform_scale != Vector2.ONE:
		offset_transform_scale = offset_transform_scale.lerp(Vector2.ONE, minf(1.0, delta * 14.0))
	if _intent_crest != null and _intent_crest.visible:
		_intent_crest.position.y = maxf(0.0, _mesh_view.position.y - 24.0) + sin(_anim_t * 3.4 + _anim_phase) * 2.5
	if _rng.randf() < delta * 12.0:
		_spawn_aura_mote()
	var i: int = _aura_particles.size() - 1
	while i >= 0:
		var m: Dictionary = _aura_particles[i]
		var nt: float = float(m["t"]) + delta
		if nt >= float(m["dur"]):
			_aura_particles.remove_at(i)
		else:
			m["t"] = nt
			m["p"] = (m["p"] as Vector2) + (m["v"] as Vector2) * delta
		i -= 1
	queue_redraw()


func _draw_living_mesh() -> void:
	if _mesh_view == null or _sprite_tex == null:
		return
	_mesh_view.draw_mesh(_get_shared_mesh(), _sprite_tex)


func _draw_intent_crest() -> void:
	if _intent_crest == null or _intent_kind == "":
		return
	var cw: float = _intent_crest.size.x
	var ch: float = _intent_crest.size.y
	var cy: float = ch * 0.5

	# Sculpted dark-iron pill + riveted antique-brass diamond icon anchor
	var bg_r: Rect2 = Rect2(14.0, 5.0, cw - 28.0, ch - 10.0)
	_intent_crest.draw_rect(Rect2(bg_r.position + Vector2(0.0, 2.0), bg_r.size), Color(0.0, 0.0, 0.0, 0.55))
	_intent_crest.draw_rect(bg_r, Color(0.08, 0.07, 0.10, 0.92))
	_intent_crest.draw_rect(bg_r, _intent_col, false, 1.8)

	var ic: Vector2 = Vector2(24.0, cy)
	var intent_tex: Texture2D = ArtRegistry.get_intent_icon(_intent_kind)
	if intent_tex != null:
		_intent_crest.draw_texture_rect(intent_tex, Rect2(ic - Vector2(11.5, 11.5), Vector2(23.0, 23.0)), false)
	else:
		_intent_crest.draw_circle(ic, 8.0, _intent_col)

	var font: Font = UiTheme.get_ui_font()
	if font != null:
		_intent_crest.draw_string(font, Vector2(36.0, cy + 5.0), _intent_value, HORIZONTAL_ALIGNMENT_CENTER, bg_r.end.x - 38.0, 12, Color("#FFF8EB"))


func _draw_bot_hud() -> void:
	if _bot_panel == null:
		return
	var hp_holder: Control = _bot_panel.get_node_or_null("HpBarHolder") as Control
	if hp_holder == null:
		return
	var r: Rect2 = Rect2(hp_holder.position, hp_holder.size)
	_bot_panel.draw_rect(r.grow(2.0), Color(0.04, 0.05, 0.08, 0.86))
	_bot_panel.draw_rect(r.grow(1.5), Color(0.62, 0.48, 0.30, 0.72), false, 1.0)
	if _shield_badge != null:
		_shield_badge.visible = (_shield > 0)
		_shield_badge.queue_redraw()


func _draw_shield_badge() -> void:
	if _shield_badge == null or _shield <= 0:
		return
	var sc: Vector2 = _shield_badge.size * 0.5
	var sh_tex: Texture2D = ArtRegistry.get_icon_texture("stat_shield")
	if sh_tex != null:
		_shield_badge.draw_texture_rect(sh_tex, Rect2(sc - Vector2(13.0, 13.0), Vector2(26.0, 26.0)), false)
	else:
		var sh_pts: PackedVector2Array = PackedVector2Array([
			sc + Vector2(0.0, -11.5), sc + Vector2(11.5, -7.0), sc + Vector2(10.0, 3.5),
			sc + Vector2(0.0, 12.0), sc + Vector2(-10.0, 3.5), sc + Vector2(-11.5, -7.0),
		])
		_shield_badge.draw_colored_polygon(sh_pts, Color("#1D4E89"))
		_shield_badge.draw_polyline(PackedVector2Array([sh_pts[0], sh_pts[1], sh_pts[2], sh_pts[3], sh_pts[4], sh_pts[5], sh_pts[0]]), Color("#93C5FD"), 1.6, true)
	var font: Font = UiTheme.get_ui_font()
	if font != null:
		var stxt: String = str(_shield) if _shield < 1000 else ("%.1fk" % (float(_shield) / 1000.0))
		_shield_badge.draw_string(font, Vector2(0.0, sc.y + 3.0), stxt, HORIZONTAL_ALIGNMENT_CENTER, _shield_badge.size.x, 8, Color("#FFFFFF"))


func _draw_status_gems() -> void:
	if _status_strip == null:
		return
	var cx: float = _status_strip.size.x * 0.5
	var badges: Array[Dictionary] = []
	if entity_kind == "player":
		badges.append({ "txt": UiTheme.element_cn(_element), "col": UiTheme.element_color(_element), "icon": "elem_" + _element })
		if _dodge > 0:
			badges.append({ "txt": "闪%d" % _dodge, "col": Color("#6EE7B7"), "icon": "stat_dodge" })
		if _in_overdrive:
			badges.append({ "txt": "狂暴", "col": UiTheme.COL_OVERDRIVE, "icon": "stat_overload" })
	elif entity_kind == "enemy":
		if _weak_el != "":
			badges.append({ "txt": "弱%s" % UiTheme.element_cn(_weak_el).left(1), "col": UiTheme.element_color(_weak_el), "icon": "stat_weak" })
		if _resist_el != "":
			badges.append({ "txt": "抗%s" % UiTheme.element_cn(_resist_el).left(1), "col": Color("#94A3B8"), "icon": "stat_resist" })
		if _burn_turns > 0:
			badges.append({ "txt": "燃%d" % _burn_val, "col": UiTheme.COL_THERMAL, "icon": "stat_burn" })
		if _weaken:
			badges.append({ "txt": "虚", "col": Color("#FCD34D"), "icon": "stat_weak" })
		if _collapse_stacks > 0:
			badges.append({ "txt": "坍%d" % _collapse_stacks, "col": UiTheme.COL_GRAVITY, "icon": "tile_gravity_well" })
	else:
		badges.append({ "txt": "爆燃" if unit_def_id == "barrel" else "障壁", "col": UiTheme.COL_GOLD, "icon": "stat_burn" if unit_def_id == "barrel" else "stat_shield" })

	var font: Font = UiTheme.get_ui_font()
	var chip_w: float = 42.0
	var gap: float = 4.0
	var total_w: float = float(badges.size()) * chip_w + float(maxi(0, badges.size() - 1)) * gap
	var x0: float = cx - total_w * 0.5
	for i: int in range(badges.size()):
		var b: Dictionary = badges[i]
		var col: Color = b["col"] as Color
		var rr: Rect2 = Rect2(x0 + float(i) * (chip_w + gap), 1.0, chip_w, 14.0)
		_status_strip.draw_rect(rr, Color(0.06, 0.08, 0.12, 0.88))
		_status_strip.draw_rect(rr, Color(col.r, col.g, col.b, 0.82), false, 1.0)
		var b_tex: Texture2D = ArtRegistry.get_icon_texture(str(b.get("icon", "")))
		var text_x: float = rr.position.x
		var text_w: float = chip_w
		if b_tex != null:
			_status_strip.draw_texture_rect(b_tex, Rect2(rr.position.x + 2.0, rr.position.y + 1.0, 12.0, 12.0), false)
			text_x += 14.0
			text_w -= 14.0
		if font != null:
			_status_strip.draw_string(font, Vector2(text_x, rr.position.y + 10.5), str(b["txt"]), HORIZONTAL_ALIGNMENT_CENTER, text_w, 8, col.lerp(Color.WHITE, 0.25))


func _draw() -> void:
	var cx: float = size.x * 0.5
	var foot_y: float = size.y - _strip_h()
	var body_w: float = _mesh_view.size.x if _mesh_view != null else size.x * 0.7
	var foot_r: float = clampf(body_w * 0.34, 18.0, 74.0) * (1.25 if size_tiles >= 2 else 1.0)

	# 1. Grounding: long soft cast shadow toward bottom-right, layered ambient occlusion and a
	#    tight contact shadow right under the boots (no pedestal / plate under the feet).
	var sx_shift: float = _lunge_lean * 22.0
	var fc: Vector2 = Vector2(cx + sx_shift, foot_y - 1.0)
	draw_set_transform(fc + Vector2(foot_r * 0.55, foot_r * 0.10), -0.30, Vector2(1.0, 0.20))
	for li: int in range(4):
		var lr: float = foot_r * (1.55 - float(li) * 0.18)
		draw_circle(Vector2(foot_r * 0.55, 0.0), lr, Color(0.0, 0.0, 0.0, 0.07))
	draw_set_transform(fc, 0.0, Vector2(1.0, 0.26))
	draw_circle(Vector2.ZERO, foot_r * 1.18, Color(0.0, 0.0, 0.0, 0.16))
	draw_circle(Vector2.ZERO, foot_r * 0.92, Color(0.0, 0.0, 0.0, 0.22))
	draw_circle(Vector2.ZERO, foot_r * 0.66, Color(0.0, 0.0, 0.0, 0.30))
	draw_set_transform(fc + Vector2(0.0, 1.0), 0.0, Vector2(1.0, 0.24))
	draw_circle(Vector2.ZERO, foot_r * 0.40, Color(0.0, 0.0, 0.0, 0.55))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 2. Living aura motes (smoke, embers, element energy, overdrive flames)
	for m: Dictionary in _aura_particles:
		var frac: float = float(m["t"]) / float(m["dur"])
		var alpha: float = (1.0 - frac) * (0.45 if bool(m["smoke"]) else 0.90)
		var col: Color = m["col"] as Color
		var rad: float = float(m["sz"]) * (1.0 + frac * 1.4 if bool(m["smoke"]) else (1.0 - frac * 0.4))
		draw_circle(m["p"] as Vector2, rad, Color(col.r, col.g, col.b, alpha))

	# 3. Hero active element ring / overdrive inferno halo at the feet
	if entity_kind == "player":
		var el_col: Color = UiTheme.COL_OVERDRIVE if _in_overdrive else UiTheme.element_color(_element)
		draw_set_transform(Vector2(cx, foot_y - 1.0), 0.0, Vector2(1.0, 0.26))
		var pulse_r: float = foot_r * 1.05 + sin(_anim_t * 4.2) * 2.0
		draw_arc(Vector2.ZERO, pulse_r, _anim_t * 1.6, _anim_t * 1.6 + PI * 1.35, 22, Color(el_col.r * 1.3, el_col.g * 1.3, el_col.b * 1.3, 0.62), 2.6, true)
		if _in_overdrive:
			draw_arc(Vector2.ZERO, pulse_r + 9.0, -_anim_t * 2.2, -_anim_t * 2.2 + PI * 1.5, 24, Color(1.7, 0.72, 0.18, 0.72), 3.0, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 4. Shield = glowing halo ring around the boots (never covers the character body)
	if _shield > 0:
		var sr: float = foot_r * 1.32
		var sp: float = 0.75 + 0.25 * sin(_anim_t * 3.2 + _anim_phase)
		draw_set_transform(Vector2(cx, foot_y - 1.0), 0.0, Vector2(1.0, 0.27))
		draw_circle(Vector2.ZERO, sr, Color(0.28, 0.68, 1.0, 0.10 * sp))
		draw_arc(Vector2.ZERO, sr, 0.0, TAU, 40, Color(0.55, 1.15, 1.75, 0.80 * sp), 3.2, true)
		draw_arc(Vector2.ZERO, sr * 0.80, -_anim_t * 1.1, -_anim_t * 1.1 + PI * 1.2, 28, Color(0.80, 1.35, 1.95, 0.70), 2.0, true)
		for ti: int in range(6):
			var ta: float = _anim_t * 0.8 + float(ti) * TAU / 6.0
			draw_circle(Vector2(cos(ta), sin(ta)) * sr, 3.4, Color(0.85, 1.4, 2.0, 0.85 * sp))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


	# 5. Acting-enemy focus spotlight ring during sequential enemy playback
	if _acting_highlight and entity_kind == "enemy":
		var ar: float = foot_r * 1.44 + sin(_anim_t * 7.5) * 3.0
		draw_set_transform(Vector2(cx, foot_y - 1.0), 0.0, Vector2(1.0, 0.28))
		draw_circle(Vector2.ZERO, ar, Color(1.0, 0.42, 0.18, 0.16))
		draw_arc(Vector2.ZERO, ar, 0.0, TAU, 40, Color(1.75, 0.85, 0.28, 0.94), 3.4, true)
		draw_arc(Vector2.ZERO, ar * 0.82, _anim_t * 2.4, _anim_t * 2.4 + PI * 1.4, 28, Color(1.85, 0.34, 0.24, 0.86), 2.4, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 6. Hover selection golden focus halo (strictly preserves z_index = 5 + row!)
	if _hover_highlight and not _dying:
		var hp_p: float = 0.78 + 0.22 * sin(_anim_t * 5.2 + _anim_phase)
		var hr: float = foot_r * 1.36 + sin(_anim_t * 4.8) * 2.2
		draw_set_transform(Vector2(cx, foot_y - 1.0), 0.0, Vector2(1.0, 0.27))
		draw_circle(Vector2.ZERO, hr, Color(1.0, 0.82, 0.36, 0.14 * hp_p))
		draw_arc(Vector2.ZERO, hr, 0.0, TAU, 36, Color(1.68, 1.32, 0.48, 0.92 * hp_p), 2.8, true)
		draw_arc(Vector2.ZERO, hr * 0.82, -_anim_t * 1.8, -_anim_t * 1.8 + PI * 1.35, 24, Color(1.95, 1.66, 0.84, 0.80 * hp_p), 1.8, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _exit_tree() -> void:
	for tw: Tween in [_move_tween, _react_tween, _lunge_tween, _flash_tween, _trail_tween, _entry_tween, _shield_tween, _hp_shake_tween, _dissolve_tween, _fade_tween]:
		if tw != null and tw.is_valid():
			tw.kill()
