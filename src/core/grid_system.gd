class_name GridSystem
extends RefCounted
## 2D 6×3 battlefield helpers. Tile index = y * grid_width + x.
## x = 0..2 is the player side, x = 3..5 the enemy side; y = 0 back row, y = 2 front row.
## Multi-tile enemies (size_tiles > 1) occupy adjacent tiles in the SAME row: origin .. origin + size - 1.

const DIR_NONE: Vector2i = Vector2i(0, 0)
const DIR_LEFT: Vector2i = Vector2i(-1, 0)
const DIR_RIGHT: Vector2i = Vector2i(1, 0)
const DIR_UP: Vector2i = Vector2i(0, -1)
const DIR_DOWN: Vector2i = Vector2i(0, 1)
const DIRS4: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]

## Card range bands in Manhattan distance (2D): close reaches the whole front enemy column from the
## centre tile, mid reaches every enemy tile from the centre tile.
const RANGE_CLOSE_MAX: int = 3
const RANGE_MID_MAX: int = 5

const INTENT_PATTERNS: Array[String] = [
	"self", "front_1", "front_2", "front_3", "line_left", "global_player", "player_and_adj",
	"locked_tiles", "tiles_0_1_2", "tiles_0_1_2_3", "all", "row", "player_row", "player_col",
]


# ---------------------------------------------------------------------------
# Coordinates
# ---------------------------------------------------------------------------

static func grid_w(state: BattleState) -> int:
	return maxi(1, state.grid_width)


static func grid_h(state: BattleState) -> int:
	return maxi(1, state.grid_height)


static func is_valid_tile(state: BattleState, t: int) -> bool:
	return t >= 0 and t < state.grid_size


static func tile_of(state: BattleState, x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= grid_w(state) or y >= grid_h(state):
		return -1
	return y * grid_w(state) + x


static func xy_of(state: BattleState, t: int) -> Vector2i:
	var w: int = grid_w(state)
	var x: int = posmod(t, w)
	return Vector2i(x, int(float(t - x) / float(w)))


static func step(state: BattleState, t: int, dir: Vector2i) -> int:
	if not is_valid_tile(state, t):
		return -1
	var p: Vector2i = xy_of(state, t) + dir
	return tile_of(state, p.x, p.y)


static func manhattan(state: BattleState, a: int, b: int) -> int:
	var pa: Vector2i = xy_of(state, a)
	var pb: Vector2i = xy_of(state, b)
	return absi(pa.x - pb.x) + absi(pa.y - pb.y)


static func are_adjacent(state: BattleState, a: int, b: int) -> bool:
	return manhattan(state, a, b) == 1


static func neighbors4(state: BattleState, t: int) -> Array[int]:
	var out: Array[int] = []
	for d: Vector2i in DIRS4:
		var n: int = step(state, t, d)
		if n >= 0:
			out.append(n)
	return out


static func tiles_in_radius(state: BattleState, center: int, radius: int) -> Array[int]:
	var out: Array[int] = []
	if not is_valid_tile(state, center):
		return out
	for t: int in range(state.grid_size):
		if manhattan(state, center, t) <= radius:
			out.append(t)
	return out


static func footprint_at(state: BattleState, origin: int, size_tiles: int) -> Array[int]:
	var out: Array[int] = []
	if not is_valid_tile(state, origin):
		return out
	var p: Vector2i = xy_of(state, origin)
	for i: int in range(maxi(1, size_tiles)):
		var t: int = tile_of(state, p.x + i, p.y)
		if t >= 0:
			out.append(t)
	return out


static func enemy_footprint(state: BattleState, enemy: Dictionary) -> Array[int]:
	return footprint_at(state, int(enemy.get("tile", -1)), int(enemy.get("size_tiles", 1)))


static func enemy_distance_to_tile(state: BattleState, enemy: Dictionary, t: int) -> int:
	var best: int = 999
	for ft: int in enemy_footprint(state, enemy):
		best = mini(best, manhattan(state, ft, t))
	return best


static func enemy_closest_tile(state: BattleState, enemy: Dictionary, t: int) -> int:
	var best: int = 999
	var best_t: int = int(enemy.get("tile", -1))
	for ft: int in enemy_footprint(state, enemy):
		var d: int = manhattan(state, ft, t)
		if d < best:
			best = d
			best_t = ft
	return best_t


static func enemy_pair_distance(state: BattleState, a: Dictionary, b: Dictionary) -> int:
	var best: int = 999
	for ft: int in enemy_footprint(state, b):
		best = mini(best, enemy_distance_to_tile(state, a, ft))
	return best


static func can_place_footprint(state: BattleState, origin: int, size_tiles: int, self_kind: String = "", self_uid: int = -1) -> bool:
	if not is_valid_tile(state, origin):
		return false
	var p: Vector2i = xy_of(state, origin)
	if p.x + maxi(1, size_tiles) > grid_w(state):
		return false
	for t: int in footprint_at(state, origin, size_tiles):
		var occ: Dictionary = state.get_entity_at_tile(t)
		if occ.is_empty():
			continue
		if str(occ.get("kind", "")) == self_kind and int(occ.get("uid", -2)) == self_uid:
			continue
		return false
	return true


## Tiles a footprint would newly enter when stepping one tile in `dir` (-1 marks a wall).
static func footprint_leading_tiles(state: BattleState, origin: int, size_tiles: int, dir: Vector2i) -> Array[int]:
	var fp: Array[int] = footprint_at(state, origin, size_tiles)
	var out: Array[int] = []
	for t: int in fp:
		var n: int = step(state, t, dir)
		if n < 0:
			out.append(-1)
		elif not fp.has(n):
			out.append(n)
	return out


# ---------------------------------------------------------------------------
# Directions
# ---------------------------------------------------------------------------

## Unit step along the dominant axis from `from_tile` toward `to_tile` (ties prefer horizontal).
static func direction_to(state: BattleState, from_tile: int, to_tile: int) -> Vector2i:
	var d: Vector2i = xy_of(state, to_tile) - xy_of(state, from_tile)
	if d == DIR_NONE:
		return DIR_NONE
	if absi(d.x) >= absi(d.y):
		return Vector2i(signi(d.x), 0)
	return Vector2i(0, signi(d.y))


## Direction that moves a unit standing on `unit_tile` away from `from_tile`.
static func direction_away(state: BattleState, from_tile: int, unit_tile: int) -> Vector2i:
	var d: Vector2i = direction_to(state, from_tile, unit_tile)
	return DIR_RIGHT if d == DIR_NONE else d


## Direction that moves a unit standing on `unit_tile` toward `target_tile`.
static func direction_toward(state: BattleState, unit_tile: int, target_tile: int) -> Vector2i:
	return direction_to(state, unit_tile, target_tile)


static func direction_from_name(dir_name: String) -> Vector2i:
	match dir_name:
		"left":
			return DIR_LEFT
		"right":
			return DIR_RIGHT
		"up":
			return DIR_UP
		"down":
			return DIR_DOWN
	return DIR_NONE


# ---------------------------------------------------------------------------
# Range & anchors
# ---------------------------------------------------------------------------

static func is_in_range(state: BattleState, range_band: String, target_tile: int, target_size: int) -> bool:
	if range_band == "global" or range_band == "":
		return true
	var min_dist: int = 999
	for t: int in footprint_at(state, target_tile, target_size):
		min_dist = mini(min_dist, manhattan(state, state.player_tile, t))
	if range_band == "close":
		return min_dist >= 1 and min_dist <= RANGE_CLOSE_MAX
	if range_band == "mid":
		return min_dist >= 1 and min_dist <= RANGE_MID_MAX
	return true


static func is_enemy_rooted(state: BattleState, enemy: Dictionary) -> bool:
	for idx: int in enemy_footprint(state, enemy):
		var te: Dictionary = state.tile_effects[idx]
		if bool(te.get("anchor", false)):
			return true
	return false


static func is_enemy_in_well(state: BattleState, enemy: Dictionary) -> bool:
	for idx: int in enemy_footprint(state, enemy):
		var te: Dictionary = state.tile_effects[idx]
		var kind: String = str(te.get("kind", ""))
		if kind == "gravity_well" or kind == "singularity_well":
			return true
	return false


static func is_enemy_in_tile_kind(state: BattleState, enemy: Dictionary, tile_kind: String) -> bool:
	for idx: int in enemy_footprint(state, enemy):
		var te: Dictionary = state.tile_effects[idx]
		if str(te.get("kind", "")) == tile_kind:
			return true
	return false


static func place_tile(state: BattleState, tile_idx: int, tile_id: String, turns: int, engine: Variant, from_player: bool = true) -> void:
	if tile_idx < 0 or tile_idx >= state.grid_size:
		return
	var weather: Dictionary = state.get_effective_weather_dict()
	var effective_turns: int = turns
	if tile_id == "fire":
		effective_turns += int(roundf(float(weather.get("fire_bonus_turns", 0))))

	var existing: Dictionary = state.tile_effects[tile_idx]
	var ex_kind: String = str(existing.get("kind", ""))

	# Trigger Furnace passive when player creates/upgrades fire or oxygen tiles
	if from_player and state.starter_core_id == "furnace" and (tile_id == "fire" or tile_id == "oxygen"):
		state.furnace_burn_bonus += 50
		if engine != null:
			engine.call("add_overload", 1000)

	# Empty tile
	if ex_kind == "":
		state.tile_effects[tile_idx] = _make_tile_entry(state, tile_id, effective_turns, 1)
		state.logs.append("TILE_PLACE %d %s (%dt)" % [tile_idx, tile_id, effective_turns])
		state.push_visual_event({ "type": "tile_place", "tile": tile_idx, "tile_id": tile_id, "upgraded": false })
		return

	# Same-element overlap upgrades
	if ex_kind == "fire" and tile_id == "fire":
		state.tile_effects[tile_idx] = _make_tile_entry(state, "lava", maxi(3, effective_turns), 2)
		if bool(existing.get("molten_cage", false)):
			var lava_te: Dictionary = state.tile_effects[tile_idx]
			lava_te["molten_cage"] = true
			lava_te["anchor"] = true
			lava_te["cage_bonus_dmg"] = int(existing.get("cage_bonus_dmg", 0))
			lava_te["gravity_dmg_mult_pct"] = 150
		state.logs.append("TILE_UPGRADE %d fire->lava" % tile_idx)
		state.push_visual_event({ "type": "tile_place", "tile": tile_idx, "tile_id": "lava", "upgraded": true })
		return
	if ex_kind == "lava" and tile_id == "fire":
		existing["turns"] = maxi(int(existing.get("turns", 1)), maxi(3, effective_turns))
		state.logs.append("TILE_REFRESH %d lava" % tile_idx)
		return
	if ex_kind == "gravity_well" and tile_id == "gravity_well":
		var sing: Dictionary = _make_tile_entry(state, "singularity_well", maxi(3, effective_turns), 2)
		if bool(existing.get("molten_cage", false)):
			sing["molten_cage"] = true
			sing["fire_dot_dmg"] = int(existing.get("fire_dot_dmg", 400))
			sing["cage_bonus_dmg"] = int(existing.get("cage_bonus_dmg", 0))
		state.tile_effects[tile_idx] = sing
		state.logs.append("TILE_UPGRADE %d gravity_well->singularity_well" % tile_idx)
		state.push_visual_event({ "type": "tile_place", "tile": tile_idx, "tile_id": "singularity_well", "upgraded": true })
		return
	if ex_kind == "singularity_well" and tile_id == "gravity_well":
		existing["turns"] = maxi(int(existing.get("turns", 1)), maxi(3, effective_turns))
		return
	if ex_kind == "oxygen" and tile_id == "oxygen":
		existing["turns"] = maxi(int(existing.get("turns", 1)), effective_turns)
		existing["tier"] = 2
		state.logs.append("TILE_UPGRADE %d oxygen->high_pressure" % tile_idx)
		state.push_visual_event({ "type": "tile_place", "tile": tile_idx, "tile_id": "oxygen", "upgraded": true })
		return
	if ex_kind == "accel_rail" and tile_id == "accel_rail":
		existing["turns"] = maxi(int(existing.get("turns", 1)), effective_turns)
		existing["tier"] = 2
		state.logs.append("TILE_UPGRADE %d accel_rail->hyper_rail" % tile_idx)
		state.push_visual_event({ "type": "tile_place", "tile": tile_idx, "tile_id": "accel_rail", "upgraded": true })
		return
	if ex_kind == "emp_field" and tile_id == "emp_field":
		existing["turns"] = maxi(int(existing.get("turns", 1)), effective_turns)
		state.logs.append("TILE_REFRESH %d emp_field" % tile_idx)
		state.push_visual_event({ "type": "tile_place", "tile": tile_idx, "tile_id": "emp_field", "upgraded": false })
		return
	if tile_id == "singularity_well" and (ex_kind == "gravity_well" or ex_kind == "singularity_well"):
		var s2: Dictionary = _make_tile_entry(state, "singularity_well", maxi(3, effective_turns), 2)
		state.tile_effects[tile_idx] = s2
		return

	# Cross-element reaction 1: fire/lava ∩ oxygen -> Deflagration
	var ex_is_fire: bool = (ex_kind == "fire" or ex_kind == "lava")
	var new_is_fire: bool = (tile_id == "fire" or tile_id == "lava")
	if (ex_is_fire and tile_id == "oxygen") or (ex_kind == "oxygen" and new_is_fire):
		var oxy_tier: int = int(existing.get("tier", 1)) if ex_kind == "oxygen" else 1
		state.stats_reactions += 1
		state.logs.append("REACTION deflagration at %d" % tile_idx)
		state.tile_effects[tile_idx] = _make_tile_entry(state, "fire", maxi(2, effective_turns), 1)
		if engine != null:
			engine.call("trigger_deflagration", tile_idx, oxy_tier)
		return

	# Cross-element reaction 2: fire/lava ∩ gravity_well/singularity_well -> Molten Cage
	var ex_is_well: bool = (ex_kind == "gravity_well" or ex_kind == "singularity_well")
	var new_is_well: bool = (tile_id == "gravity_well" or tile_id == "singularity_well")
	if (ex_is_fire and new_is_well) or (ex_is_well and new_is_fire):
		state.stats_reactions += 1
		existing["molten_cage"] = true
		existing["anchor"] = true
		existing["turns"] = maxi(int(existing.get("turns", 1)), effective_turns)
		if not existing.has("cage_bonus_dmg"):
			existing["cage_bonus_dmg"] = 0
		if ex_is_fire:
			existing["gravity_dmg_mult_pct"] = 150
		else:
			existing["fire_dot_dmg"] = 800 if tile_id == "lava" else 400
		state.logs.append("REACTION molten_cage at %d" % tile_idx)
		state.push_visual_event({ "type": "reaction", "id": "molten_cage", "tile": tile_idx })
		return

	# Otherwise replace with the new tile effect
	state.tile_effects[tile_idx] = _make_tile_entry(state, tile_id, effective_turns, 1)


static func _make_tile_entry(state: BattleState, tile_id: String, turns: int, tier: int) -> Dictionary:
	var def: Dictionary = state.gd.get_tile(tile_id) if state.gd != null else {}
	return {
		"kind": tile_id,
		"turns": turns,
		"tier": tier,
		"dot_dmg": int(roundf(float(def.get("dot_dmg", 0)))),
		"anchor": bool(def.get("anchor", false)),
		"gravity_dmg_mult_pct": int(roundf(float(def.get("gravity_dmg_mult_pct", 100)))),
		"molten_cage": false,
		"cage_bonus_dmg": 0,
		"fire_dot_dmg": 0,
	}




## Legacy horizontal wrapper: positive delta = right, negative = left.
static func displace_unit(
	state: BattleState,
	kind: String,
	uid: int,
	delta: int,
	engine: Variant,
	chain_depth: int = 0,
	source_card: CardInstance = null,
	is_pull_action: bool = false
) -> int:
	if delta == 0:
		return 0
	var dir: Vector2i = DIR_RIGHT if delta > 0 else DIR_LEFT
	return displace_unit_dir(state, kind, uid, dir, absi(delta), engine, chain_depth, source_card, is_pull_action)


## Moves a unit up to `steps` tiles in a 4-way direction, resolving walls, collisions, chain pushes
## and ground effects (fire/lava, gravity wells, accel rails) tile by tile along the travel direction.
static func displace_unit_dir(
	state: BattleState,
	kind: String,
	uid: int,
	dir: Vector2i,
	steps: int,
	engine: Variant,
	chain_depth: int = 0,
	source_card: CardInstance = null,
	is_pull_action: bool = false
) -> int:
	if steps <= 0 or dir == DIR_NONE:
		return 0
	var max_steps: int = int(roundf(float(state.gd.tile_config.get("max_chain_steps", 12)))) if state.gd != null else 12
	if chain_depth >= max_steps:
		state.logs.append("DISPLACE_CHAIN_CAP")
		return 0

	var steps_left: int = steps
	var moved_total: int = 0

	if kind == "player":
		var anchor_st: Dictionary = state.player_statuses.get("anchor_self", {}) as Dictionary
		if int(anchor_st.get("turns", 0)) > 0:
			state.logs.append("PLAYER_ANCHORED")
			return 0
		var p_start: int = state.player_tile
		var steps_done: int = 0
		while steps_left > 0 and chain_depth + steps_done < max_steps:
			var next_tile: int = step(state, state.player_tile, dir)
			if next_tile < 0:
				if engine != null:
					engine.call("apply_collision_damage", "player", 0, 100, source_card)
				break
			var occ: Dictionary = state.get_entity_at_tile(next_tile)
			if not occ.is_empty():
				var occ_kind: String = str(occ.get("kind", ""))
				var occ_uid: int = int(occ.get("uid", -1))
				if engine != null:
					engine.call("apply_collision_damage", "player", 0, 100, source_card)
					engine.call("apply_collision_damage", occ_kind, occ_uid, 100, source_card)
				displace_unit_dir(state, occ_kind, occ_uid, dir, steps_left, engine, chain_depth + steps_done + 1, source_card, is_pull_action)
				break
			state.player_tile = next_tile
			moved_total += 1
			steps_left -= 1
			steps_done += 1
			var te: Dictionary = state.tile_effects[next_tile]
			var tk: String = str(te.get("kind", ""))
			if tk == "accel_rail":
				var tier: int = int(te.get("tier", 1))
				steps_left += 2 if tier >= 2 else 1
			elif tk == "gravity_well" or tk == "singularity_well":
				break
		if moved_total > 0:
			state.push_visual_event({ "type": "move", "kind": "player", "uid": 0, "from_tile": p_start, "to_tile": state.player_tile })
		return moved_total

	if kind == "enemy":
		var enemy: Dictionary = state.get_enemy_by_uid(uid)
		if enemy.is_empty() or not bool(enemy.get("alive", false)):
			return 0
		if is_enemy_rooted(state, enemy):
			var hp_def_r: Dictionary = state.gd.get_reaction("heavy_pinball") if state.gd != null else {}
			var tremor_dmg: int = int(roundf(float(hp_def_r.get("rooted_tremor_dmg", 250))))
			state.logs.append("ANCHOR_TREMOR %s %d" % [str(enemy.get("enemy_id", "")), tremor_dmg])
			if engine != null:
				engine.call("deal_direct_damage_to_enemy", uid, tremor_dmg, false, "anchor_tremor")
			return 0

		var sz: int = int(enemy.get("size_tiles", 1))
		var e_start: int = int(enemy.get("tile", 0))
		var steps_done: int = 0
		while steps_left > 0 and chain_depth + steps_done < max_steps:
			if not bool(enemy.get("alive", false)):
				break
			var cur_tile: int = int(enemy.get("tile", 0))
			var leading: Array[int] = footprint_leading_tiles(state, cur_tile, sz, dir)
			if leading.has(-1) or leading.is_empty():
				if engine != null:
					engine.call("apply_collision_damage", "enemy", uid, 100, source_card)
				break
			var occ: Dictionary = {}
			var check_tile: int = -1
			for lt: int in leading:
				var o: Dictionary = state.get_entity_at_tile(lt)
				if o.is_empty():
					continue
				if str(o.get("kind", "")) == "enemy" and int(o.get("uid", -1)) == uid:
					continue
				occ = o
				check_tile = lt
				break
			if not occ.is_empty():
				var occ_kind: String = str(occ.get("kind", ""))
				var occ_uid: int = int(occ.get("uid", -1))
				var mult_pct: int = 100
				if engine != null:
					engine.call("apply_collision_damage", "enemy", uid, mult_pct, source_card)
					engine.call("apply_collision_damage", occ_kind, occ_uid, mult_pct, source_card)
				# Overram weaken module
				if state.has_module("overram_weaken") and occ_kind == "enemy":
					_apply_status_on_enemy(enemy, "weaken", 1, 1)
					var other_e: Dictionary = state.get_enemy_by_uid(occ_uid)
					if not other_e.is_empty():
						_apply_status_on_enemy(other_e, "weaken", 1, 1)
				# Ember trail burn spread on collision
				if occ_kind == "enemy":
					var e_statuses: Dictionary = enemy.get("statuses", {}) as Dictionary
					if e_statuses.has("burn"):
						var b_data: Dictionary = e_statuses["burn"] as Dictionary
						var other_e2: Dictionary = state.get_enemy_by_uid(occ_uid)
						if not other_e2.is_empty() and bool(other_e2.get("alive", false)):
							_apply_burn_spread(other_e2, int(b_data.get("value", 0)) * 2, int(b_data.get("turns", 1)))
							state.stats_reactions += 1
							state.logs.append("REACTION ember_trail_spread %d->%d" % [uid, occ_uid])
							state.push_visual_event({ "type": "reaction", "id": "ember_trail", "tile": check_tile })
				displace_unit_dir(state, occ_kind, occ_uid, dir, steps_left, engine, chain_depth + steps_done + 1, source_card, is_pull_action)
				break

			# Advance the whole footprint one tile
			var prev_fp: Array[int] = footprint_at(state, cur_tile, sz)
			var next_origin: int = step(state, cur_tile, dir)
			enemy["tile"] = next_origin
			enemy["displaced_this_turn"] = true
			moved_total += 1
			steps_left -= 1
			steps_done += 1
			var new_fp: Array[int] = footprint_at(state, next_origin, sz)

			# Singularity core passive: collapse stack per tile pulled
			if is_pull_action and state.starter_core_id == "singularity":
				_add_collapse_stack(enemy, 1)

			# Ember trail: moving burning enemy leaves fire on the vacated tile(s)
			var statuses: Dictionary = enemy.get("statuses", {}) as Dictionary
			if statuses.has("burn"):
				var burn_st: Dictionary = statuses["burn"] as Dictionary
				if int(burn_st.get("turns", 0)) > 0:
					var trailed: bool = false
					for trail_tile: int in prev_fp:
						if new_fp.has(trail_tile):
							continue
						if state.get_entity_at_tile(trail_tile).is_empty():
							trailed = true
							place_tile(state, trail_tile, "fire", 2, engine, false)
					if trailed:
						state.stats_reactions += 1

			# Enter-tile reactions on the newly stepped tile(s)
			var fire_te: Dictionary = {}
			var rail_tier: int = 0
			var well_kind: String = ""
			var stepped_tile: int = leading[0]
			for nt: int in leading:
				var nte: Dictionary = state.tile_effects[nt]
				var ntk: String = str(nte.get("kind", ""))
				if fire_te.is_empty() and (ntk == "fire" or ntk == "lava" or bool(nte.get("molten_cage", false))):
					fire_te = nte
				if ntk == "accel_rail":
					rail_tier = maxi(rail_tier, int(nte.get("tier", 1)))
				elif (ntk == "gravity_well" or ntk == "singularity_well") and well_kind == "":
					well_kind = ntk
					stepped_tile = nt
			if not fire_te.is_empty():
				var b_dmg: int = int(fire_te.get("dot_dmg", 400))
				if bool(fire_te.get("molten_cage", false)):
					b_dmg = maxi(b_dmg, int(fire_te.get("fire_dot_dmg", 400))) + int(fire_te.get("cage_bonus_dmg", 0))
				if engine != null:
					engine.call("deal_direct_damage_to_enemy", uid, b_dmg, true, "tile_entry_fire")
			if rail_tier >= 2:
				steps_left += 2
				if engine != null:
					engine.call("deal_direct_damage_to_enemy", uid, 300, false, "hyper_rail")
			elif rail_tier == 1:
				steps_left += 1
			if well_kind != "":
				var entry_dmg: int = 400 if well_kind == "singularity_well" else 200
				var hp_def: Dictionary = state.gd.get_reaction("heavy_pinball") if state.gd != null else {}
				var pin_mult: int = int(roundf(float(hp_def.get("collision_mult_pct", 150))))
				if engine != null:
					engine.call("deal_direct_damage_to_enemy", uid, entry_dmg, true, "well_entry")
					engine.call("apply_collision_damage", "enemy", uid, pin_mult, source_card)
				_apply_status_on_enemy(enemy, "weaken", 1, 1)
				state.stats_reactions += 1
				state.logs.append("REACTION heavy_pinball at %d" % stepped_tile)
				state.push_visual_event({ "type": "reaction", "id": "heavy_pinball", "tile": stepped_tile })
				break
		if moved_total > 0:
			state.push_visual_event({ "type": "move", "kind": "enemy", "uid": uid, "from_tile": e_start, "to_tile": int(enemy.get("tile", 0)) })
		return moved_total

	if kind == "obstacle":
		var obs: Dictionary = state.get_obstacle_by_uid(uid)
		if obs.is_empty() or not bool(obs.get("alive", false)):
			return 0
		var o_start: int = int(obs.get("tile", 0))
		var steps_done: int = 0
		while steps_left > 0 and chain_depth + steps_done < max_steps:
			var otile: int = int(obs.get("tile", 0))
			var next_t: int = step(state, otile, dir)
			if next_t < 0:
				if engine != null:
					engine.call("apply_collision_damage", "obstacle", uid, 100, source_card)
				break
			var occ: Dictionary = state.get_entity_at_tile(next_t)
			if not occ.is_empty():
				var occ_kind: String = str(occ.get("kind", ""))
				var occ_uid: int = int(occ.get("uid", -1))
				if engine != null:
					engine.call("apply_collision_damage", "obstacle", uid, 100, source_card)
					engine.call("apply_collision_damage", occ_kind, occ_uid, 100, source_card)
				displace_unit_dir(state, occ_kind, occ_uid, dir, steps_left, engine, chain_depth + steps_done + 1, source_card, is_pull_action)
				break
			obs["tile"] = next_t
			moved_total += 1
			steps_left -= 1
			steps_done += 1
		if moved_total > 0:
			state.push_visual_event({ "type": "move", "kind": "obstacle", "uid": uid, "from_tile": o_start, "to_tile": int(obs.get("tile", 0)) })
		return moved_total

	return 0


static func compute_enemy_intent_tiles(state: BattleState, enemy: Dictionary, action: Dictionary) -> Array[int]:
	var tiles: Array[int] = []
	var pattern: String = str(action.get("range_pattern", "self"))
	if pattern == "self" or pattern == "":
		return tiles

	var etile: int = int(enemy.get("tile", 0))
	var sz: int = int(enemy.get("size_tiles", 1))
	var own_fp: Array[int] = footprint_at(state, etile, sz)
	var e_xy: Vector2i = xy_of(state, etile)
	var left_x: int = e_xy.x
	var right_x: int = e_xy.x + sz - 1
	var row: int = e_xy.y
	var p_xy: Vector2i = xy_of(state, state.player_tile)
	var facing_dir: int = -1 if p_xy.x < left_x else 1
	var front_x: int = left_x if facing_dir < 0 else right_x
	var front_tile: int = tile_of(state, front_x, row)

	if pattern == "front_1" or pattern == "front_2" or pattern == "front_3":
		var span: int = 1
		if pattern == "front_2":
			span = 2
		elif pattern == "front_3":
			span = 3
		# 2D reach: every tile ahead of the front edge within Manhattan `span` of it.
		for t: int in range(state.grid_size):
			var q: Vector2i = xy_of(state, t)
			if (q.x - front_x) * facing_dir < 1:
				continue
			if manhattan(state, front_tile, t) <= span:
				tiles.append(t)
		return tiles

	if pattern == "line_left":
		var t: int = tile_of(state, front_x + facing_dir, row)
		while t >= 0:
			tiles.append(t)
			var occ: Dictionary = state.get_entity_at_tile(t)
			if str(occ.get("kind", "")) == "obstacle":
				break
			t = step(state, t, Vector2i(facing_dir, 0))
		return tiles

	if pattern == "global_player":
		tiles.append(state.player_tile)
		return tiles

	if pattern == "player_and_adj":
		tiles.append(state.player_tile)
		for n: int in neighbors4(state, state.player_tile):
			tiles.append(n)
		tiles.sort()
		return tiles

	if pattern == "locked_tiles":
		var locked: Array = enemy.get("locked_tiles", []) as Array
		for t_var: Variant in locked:
			var t: int = int(t_var)
			if is_valid_tile(state, t):
				tiles.append(t)
		return tiles

	if pattern == "tiles_0_1_2" or pattern == "tiles_0_1_2_3":
		var max_x: int = 2 if pattern == "tiles_0_1_2" else 3
		for x: int in range(max_x + 1):
			var t: int = tile_of(state, x, p_xy.y)
			if t >= 0 and not own_fp.has(t):
				tiles.append(t)
		return tiles

	if pattern == "row" or pattern == "player_row":
		var r: int = row if pattern == "row" else p_xy.y
		for x: int in range(grid_w(state)):
			var t: int = tile_of(state, x, r)
			if t >= 0 and not own_fp.has(t):
				tiles.append(t)
		return tiles

	if pattern == "player_col":
		for y: int in range(grid_h(state)):
			var t: int = tile_of(state, p_xy.x, y)
			if t >= 0 and not own_fp.has(t):
				tiles.append(t)
		return tiles

	if pattern == "all":
		for t: int in range(state.grid_size):
			tiles.append(t)
		return tiles

	return tiles


static func get_danger_tiles(state: BattleState) -> Array[int]:
	var danger: Array[int] = []
	var seen: Dictionary[int, bool] = {}
	for e: Dictionary in state.get_alive_enemies():
		if bool(e.get("planned_pursuit", false)):
			continue
		var def: Dictionary = state.gd.get_enemy(str(e.get("enemy_id", ""))) if state.gd != null else {}
		var actions: Array = def.get("actions", []) as Array
		if actions.is_empty():
			continue
		var act: Dictionary = actions[int(e.get("action_index", 0)) % actions.size()] as Dictionary
		if int(roundf(float(act.get("damage", 0)))) <= 0:
			continue
		var its: Array[int] = compute_enemy_intent_tiles(state, e, act)
		for t: int in its:
			if not seen.has(t):
				seen[t] = true
				danger.append(t)
	danger.sort()
	return danger


# ---------------------------------------------------------------------------
# 2D Melee Pursuit AI (crosses midline x=0..2, respects footprint & gravity_well)
# ---------------------------------------------------------------------------

static func get_enemy_pursuit_steps(state: BattleState, enemy: Dictionary, act: Dictionary) -> int:
	if act.has("pursuit_steps"):
		return maxi(0, int(roundf(float(act.get("pursuit_steps", 0)))))
	var edef: Dictionary = state.gd.get_enemy(str(enemy.get("enemy_id", ""))) if state.gd != null else {}
	return maxi(0, int(roundf(float(edef.get("pursuit_steps", 0)))))


static func get_enemy_pursuit_shield(state: BattleState, enemy: Dictionary, act: Dictionary) -> int:
	if act.has("pursuit_shield"):
		return maxi(0, int(roundf(float(act.get("pursuit_shield", 0)))))
	var edef: Dictionary = state.gd.get_enemy(str(enemy.get("enemy_id", ""))) if state.gd != null else {}
	return maxi(0, int(roundf(float(edef.get("pursuit_shield", 0)))))


static func _origin_dist_to_tile(state: BattleState, origin: int, size_tiles: int, target_tile: int) -> int:
	var best: int = 999
	for ft: int in footprint_at(state, origin, size_tiles):
		best = mini(best, manhattan(state, ft, target_tile))
	return best


static func _origin_hazard_score(state: BattleState, origin: int, size_tiles: int) -> int:
	var pen: int = 0
	for ft: int in footprint_at(state, origin, size_tiles):
		var tk: String = str(state.tile_effects[ft].get("kind", ""))
		if tk == "fire" or tk == "lava" or tk == "gravity_well" or tk == "singularity_well" or tk == "emp_field":
			pen += 1
	return pen


## Computes up to `max_steps` origin tiles along the 2D shortest path toward `state.player_tile`.
## Allows crossing the midline into x=0..2 and respects 2-wide Boss same-row footprints.
static func compute_pursuit_path(state: BattleState, enemy: Dictionary, max_steps: int) -> Array[int]:
	var out: Array[int] = []
	if max_steps <= 0 or is_enemy_rooted(state, enemy):
		return out
	var start: int = int(enemy.get("tile", -1))
	if not is_valid_tile(state, start):
		return out
	var sz: int = maxi(1, int(enemy.get("size_tiles", 1)))
	var uid: int = int(enemy.get("uid", -1))
	var ptile: int = state.player_tile
	var start_dist: int = _origin_dist_to_tile(state, start, sz, ptile)
	if start_dist <= 1:
		return out

	var dist_bfs: Dictionary[int, int] = { start: 0 }
	var parent: Dictionary[int, int] = {}
	var queue: Array[int] = [start]
	var q_head: int = 0

	var best_goal: int = start
	var best_pdist: int = start_dist
	var best_steps: int = 0
	var best_row_diff: int = absi(xy_of(state, start).y - xy_of(state, ptile).y)
	var best_haz: int = _origin_hazard_score(state, start, sz)

	while q_head < queue.size():
		var cur: int = queue[q_head]
		q_head += 1
		var cur_d: int = dist_bfs[cur]
		for d: Vector2i in DIRS4:
			var nxt: int = step(state, cur, d)
			if nxt < 0 or dist_bfs.has(nxt):
				continue
			if not can_place_footprint(state, nxt, sz, "enemy", uid):
				continue
			dist_bfs[nxt] = cur_d + 1
			parent[nxt] = cur
			queue.append(nxt)

			var pd: int = _origin_dist_to_tile(state, nxt, sz, ptile)
			var rd: int = absi(xy_of(state, nxt).y - xy_of(state, ptile).y)
			var hz: int = _origin_hazard_score(state, nxt, sz)
			var better: bool = false
			if pd < best_pdist:
				better = true
			elif pd == best_pdist:
				if cur_d + 1 < best_steps:
					better = true
				elif cur_d + 1 == best_steps:
					if rd < best_row_diff:
						better = true
					elif rd == best_row_diff and hz < best_haz:
						better = true
			if better:
				best_goal = nxt
				best_pdist = pd
				best_steps = cur_d + 1
				best_row_diff = rd
				best_haz = hz

	if best_goal == start:
		return out

	var full_path: Array[int] = []
	var node: int = best_goal
	while node != start and parent.has(node):
		full_path.append(node)
		node = parent[node]
	full_path.reverse()

	var take: int = mini(max_steps, full_path.size())
	for i: int in range(take):
		out.append(full_path[i])
	return out


## True when an enemy's scheduled attack at turn start cannot reach player_tile and it can pursue.
static func should_enemy_plan_pursuit(state: BattleState, enemy: Dictionary, act: Dictionary) -> bool:
	var dmg: int = int(roundf(float(act.get("damage", 0))))
	if dmg <= 0:
		return false
	var p_steps: int = get_enemy_pursuit_steps(state, enemy, act)
	if p_steps <= 0 or is_enemy_rooted(state, enemy):
		return false
	var pattern: String = str(act.get("range_pattern", "self"))
	if pattern == "self" or pattern == "" or pattern == "locked_tiles":
		return false
	var its: Array[int] = compute_enemy_intent_tiles(state, enemy, act)
	if its.has(state.player_tile):
		return false
	return not compute_pursuit_path(state, enemy, p_steps).is_empty()


## Executes a planned 2D pursuit step-by-step along the shortest path, respecting roots & ground tiles.
static func execute_pursuit_move(state: BattleState, enemy: Dictionary, max_steps: int, engine: Variant) -> int:
	if max_steps <= 0 or enemy.is_empty() or not bool(enemy.get("alive", false)):
		return 0
	if is_enemy_rooted(state, enemy):
		state.logs.append("PURSUIT_ROOTED %s" % str(enemy.get("enemy_id", "")))
		return 0
	var path: Array[int] = compute_pursuit_path(state, enemy, max_steps)
	if path.is_empty():
		return 0
	var uid: int = int(enemy.get("uid", -1))
	var sz: int = maxi(1, int(enemy.get("size_tiles", 1)))
	var moved: int = 0
	for next_origin: int in path:
		if not bool(enemy.get("alive", false)) or is_enemy_rooted(state, enemy):
			break
		if not can_place_footprint(state, next_origin, sz, "enemy", uid):
			break
		var prev_origin: int = int(enemy.get("tile", 0))
		var prev_fp: Array[int] = footprint_at(state, prev_origin, sz)
		enemy["tile"] = next_origin
		moved += 1
		var new_fp: Array[int] = footprint_at(state, next_origin, sz)

		# Burning enemy pursuing still trails fire on vacated tiles
		var statuses: Dictionary = enemy.get("statuses", {}) as Dictionary
		if statuses.has("burn") and int((statuses["burn"] as Dictionary).get("turns", 0)) > 0:
			for trail_t: int in prev_fp:
				if not new_fp.has(trail_t) and state.get_entity_at_tile(trail_t).is_empty():
					place_tile(state, trail_t, "fire", 2, engine, false)

		# Trigger ground entry effects on newly entered tiles
		var hit_well: bool = false
		for nt: int in new_fp:
			if prev_fp.has(nt):
				continue
			var nte: Dictionary = state.tile_effects[nt]
			var ntk: String = str(nte.get("kind", ""))
			if ntk == "fire" or ntk == "lava" or bool(nte.get("molten_cage", false)):
				var fd: int = int(nte.get("dot_dmg", 400))
				if bool(nte.get("molten_cage", false)):
					fd = maxi(fd, int(nte.get("fire_dot_dmg", 400))) + int(nte.get("cage_bonus_dmg", 0))
				if engine != null:
					engine.call("deal_direct_damage_to_enemy", uid, fd, true, "tile_entry_fire")
			if ntk == "gravity_well" or ntk == "singularity_well":
				var wd: int = 400 if ntk == "singularity_well" else 200
				if engine != null:
					engine.call("deal_direct_damage_to_enemy", uid, wd, true, "well_entry")
				hit_well = true
		if hit_well:
			break
	return moved




static func find_open_tile_far_from_player(state: BattleState, min_dist: int = 2, size_tiles: int = 1, self_uid: int = -1) -> int:
	var best_tile: int = -1
	var best_dist: int = -1
	for t: int in range(state.grid_size):
		if not can_place_footprint(state, t, size_tiles, "enemy", self_uid):
			continue
		var d: int = 999
		for ft: int in footprint_at(state, t, size_tiles):
			d = mini(d, manhattan(state, ft, state.player_tile))
		if d >= min_dist and d > best_dist:
			best_dist = d
			best_tile = t
	if best_tile == -1:
		for t: int in range(state.grid_size):
			if can_place_footprint(state, t, size_tiles, "enemy", self_uid):
				return t
	return best_tile


static func _apply_status_on_enemy(enemy: Dictionary, status_name: String, value: int, turns: int) -> void:
	var statuses: Dictionary = enemy.get("statuses", {}) as Dictionary
	if statuses.has(status_name):
		var cur: Dictionary = statuses[status_name] as Dictionary
		cur["value"] = maxi(int(cur.get("value", 0)), value)
		cur["turns"] = maxi(int(cur.get("turns", 0)), turns)
	else:
		statuses[status_name] = { "value": value, "turns": turns }
	enemy["statuses"] = statuses


static func _apply_burn_spread(enemy: Dictionary, value: int, turns: int) -> void:
	var statuses: Dictionary = enemy.get("statuses", {}) as Dictionary
	if statuses.has("burn"):
		var cur: Dictionary = statuses["burn"] as Dictionary
		cur["value"] = maxi(int(cur.get("value", 0)), value)
		cur["turns"] = maxi(int(cur.get("turns", 0)), turns)
	else:
		statuses["burn"] = { "value": value, "turns": turns }
	enemy["statuses"] = statuses


static func _add_collapse_stack(enemy: Dictionary, stacks: int) -> void:
	var statuses: Dictionary = enemy.get("statuses", {}) as Dictionary
	if statuses.has("collapse"):
		var cur: Dictionary = statuses["collapse"] as Dictionary
		cur["value"] = mini(4, int(cur.get("value", 0)) + stacks)
		cur["turns"] = 99
	else:
		statuses["collapse"] = { "value": mini(4, stacks), "turns": 99 }
	enemy["statuses"] = statuses
