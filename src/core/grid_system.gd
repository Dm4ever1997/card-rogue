class_name GridSystem
extends RefCounted


static func is_in_range(state: BattleState, range_band: String, target_tile: int, target_size: int) -> bool:
	if range_band == "global" or range_band == "":
		return true
	var min_dist: int = 999
	for offset: int in range(target_size):
		var d: int = absi(state.player_tile - (target_tile + offset))
		if d < min_dist:
			min_dist = d
	if range_band == "close":
		return min_dist >= 1 and min_dist <= 2
	if range_band == "mid":
		return min_dist >= 1 and min_dist <= 4
	return true


static func is_enemy_rooted(state: BattleState, enemy: Dictionary) -> bool:
	var etile: int = int(enemy.get("tile", -1))
	var sz: int = int(enemy.get("size_tiles", 1))
	for offset: int in range(sz):
		var idx: int = etile + offset
		if idx >= 0 and idx < state.grid_size:
			var te: Dictionary = state.tile_effects[idx]
			if bool(te.get("anchor", false)):
				return true
	return false


static func is_enemy_in_well(state: BattleState, enemy: Dictionary) -> bool:
	var etile: int = int(enemy.get("tile", -1))
	var sz: int = int(enemy.get("size_tiles", 1))
	for offset: int in range(sz):
		var idx: int = etile + offset
		if idx >= 0 and idx < state.grid_size:
			var te: Dictionary = state.tile_effects[idx]
			var kind: String = str(te.get("kind", ""))
			if kind == "gravity_well" or kind == "singularity_well":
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
	var max_steps: int = int(roundf(float(state.gd.tile_config.get("max_chain_steps", 12)))) if state.gd != null else 12
	if chain_depth >= max_steps:
		state.logs.append("DISPLACE_CHAIN_CAP")
		return 0

	var dir: int = 1 if delta > 0 else -1
	var steps_left: int = absi(delta)
	var moved_total: int = 0

	if kind == "player":
		var anchor_st: Dictionary = state.player_statuses.get("anchor_self", {}) as Dictionary
		if int(anchor_st.get("turns", 0)) > 0:
			state.logs.append("PLAYER_ANCHORED")
			return 0
		var p_start: int = state.player_tile
		var steps_done: int = 0
		while steps_left > 0 and chain_depth + steps_done < max_steps:
			var next_tile: int = state.player_tile + dir
			if next_tile < 0 or next_tile >= state.grid_size:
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
				displace_unit(state, occ_kind, occ_uid, dir * steps_left, engine, chain_depth + steps_done + 1, source_card, is_pull_action)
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
			var check_tile: int = cur_tile + sz if dir > 0 else cur_tile - 1
			if check_tile < 0 or check_tile >= state.grid_size:
				if engine != null:
					engine.call("apply_collision_damage", "enemy", uid, 100, source_card)
				break
			var occ: Dictionary = state.get_entity_at_tile(check_tile)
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
				displace_unit(state, occ_kind, occ_uid, dir * steps_left, engine, chain_depth + steps_done + 1, source_card, is_pull_action)
				break

			# Advance tile
			var prev_tile: int = cur_tile
			var next_origin: int = cur_tile + dir
			enemy["tile"] = next_origin
			enemy["displaced_this_turn"] = true
			moved_total += 1
			steps_left -= 1
			steps_done += 1

			# Singularity core passive: collapse stack per tile pulled
			if is_pull_action and state.starter_core_id == "singularity":
				_add_collapse_stack(enemy, 1)

			# Ember trail: moving burning enemy leaves fire behind
			var statuses: Dictionary = enemy.get("statuses", {}) as Dictionary
			if statuses.has("burn"):
				var burn_st: Dictionary = statuses["burn"] as Dictionary
				if int(burn_st.get("turns", 0)) > 0:
					var trail_tile: int = prev_tile if dir > 0 else prev_tile + sz - 1
					if state.get_entity_at_tile(trail_tile).is_empty() or trail_tile == prev_tile:
						state.stats_reactions += 1
						place_tile(state, trail_tile, "fire", 2, engine, false)

			# Enter tile reactions on the newly stepped tile(s)
			var stepped_tile: int = next_origin + sz - 1 if dir > 0 else next_origin
			var te: Dictionary = state.tile_effects[stepped_tile]
			var tk: String = str(te.get("kind", ""))
			if tk == "fire" or tk == "lava" or bool(te.get("molten_cage", false)):
				var b_dmg: int = int(te.get("dot_dmg", 400))
				if bool(te.get("molten_cage", false)):
					b_dmg = maxi(b_dmg, int(te.get("fire_dot_dmg", 400))) + int(te.get("cage_bonus_dmg", 0))
				if engine != null:
					engine.call("deal_direct_damage_to_enemy", uid, b_dmg, true, "tile_entry_fire")
			if tk == "accel_rail":
				var tier: int = int(te.get("tier", 1))
				if tier >= 2:
					steps_left += 2
					if engine != null:
						engine.call("deal_direct_damage_to_enemy", uid, 300, false, "hyper_rail")
				else:
					steps_left += 1
			elif tk == "gravity_well" or tk == "singularity_well":
				var entry_dmg: int = 400 if tk == "singularity_well" else 200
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
			var next_t: int = otile + dir
			if next_t < 0 or next_t >= state.grid_size:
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
				displace_unit(state, occ_kind, occ_uid, dir * steps_left, engine, chain_depth + steps_done + 1, source_card, is_pull_action)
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
	var left_edge: int = etile
	var right_edge: int = etile + sz - 1
	var facing_dir: int = -1 if state.player_tile < left_edge else 1
	var front_origin: int = left_edge if facing_dir < 0 else right_edge

	if pattern == "front_1" or pattern == "front_2" or pattern == "front_3":
		var span: int = 1
		if pattern == "front_2":
			span = 2
		elif pattern == "front_3":
			span = 3
		for step: int in range(1, span + 1):
			var t: int = front_origin + facing_dir * step
			if t >= 0 and t < state.grid_size:
				tiles.append(t)
		return tiles

	if pattern == "line_left":
		var t: int = front_origin + facing_dir
		while t >= 0 and t < state.grid_size:
			tiles.append(t)
			var occ: Dictionary = state.get_entity_at_tile(t)
			if str(occ.get("kind", "")) == "obstacle":
				break
			t += facing_dir
		return tiles

	if pattern == "global_player":
		tiles.append(state.player_tile)
		return tiles

	if pattern == "player_and_adj":
		for offset: int in [-1, 0, 1]:
			var t: int = state.player_tile + offset
			if t >= 0 and t < state.grid_size:
				tiles.append(t)
		return tiles

	if pattern == "locked_tiles":
		var locked: Array = enemy.get("locked_tiles", []) as Array
		for t_var: Variant in locked:
			var t: int = int(t_var)
			if t >= 0 and t < state.grid_size:
				tiles.append(t)
		return tiles

	if pattern == "tiles_0_1_2":
		for t: int in [0, 1, 2]:
			if t < state.grid_size:
				tiles.append(t)
		return tiles

	if pattern == "tiles_0_1_2_3":
		for t: int in [0, 1, 2, 3]:
			if t < state.grid_size:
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


static func find_open_tile_far_from_player(state: BattleState, min_dist: int = 2) -> int:
	var best_tile: int = -1
	var best_dist: int = -1
	for t: int in range(state.grid_size):
		if not state.get_entity_at_tile(t).is_empty():
			continue
		var d: int = absi(t - state.player_tile)
		if d >= min_dist and d > best_dist:
			best_dist = d
			best_tile = t
	if best_tile == -1:
		for t: int in range(state.grid_size):
			if state.get_entity_at_tile(t).is_empty():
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
