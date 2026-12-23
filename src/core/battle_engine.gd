class_name BattleEngine
extends RefCounted

var state: BattleState = BattleState.new()


static func create_battle(
	gd: GameData,
	encounter_id: String,
	starter_core_id: String,
	seed_val: int,
	deck_overrides: Array = [],
	module_ids: Array[String] = [],
	battle_opts: Dictionary = {}
) -> BattleEngine:
	var engine: BattleEngine = BattleEngine.new()
	var st: BattleState = engine.state
	st.gd = gd
	st.rng = BattleRng.new()
	st.rng.init_seed(seed_val)
	st.encounter_id = encounter_id
	st.starter_core_id = starter_core_id
	st.modules = []
	for mid: String in module_ids:
		st.modules.append(mid)

	var cfg: Dictionary = gd.run_config
	var grid_w: int = int(roundf(float(gd.tile_config.get("grid_width", gd.tile_config.get("grid_size", 6)))))
	var grid_h: int = int(roundf(float(gd.tile_config.get("grid_height", 1))))
	st.init_empty_tiles(grid_w, grid_h)

	var base_max_hp: int = int(roundf(float(cfg.get("player_base_hp", 10000))))
	st.player_max_hp = int(battle_opts.get("player_max_hp", base_max_hp))
	st.player_hp = clampi(int(battle_opts.get("player_hp", st.player_max_hp)), 1, st.player_max_hp)
	st.ep_max = int(roundf(float(cfg.get("player_base_ep_max", 4))))
	if st.has_module("entropy_expander"):
		st.ep_max += 1
	st.ep = st.ep_max

	var core: Dictionary = gd.get_starter_core(starter_core_id)
	st.current_element = str(core.get("default_element", "kinetic"))

	var enc: Dictionary = gd.get_encounter(encounter_id)
	st.backdrop_override = str(battle_opts.get("backdrop_override", ""))
	st.player_tile = int(roundf(float(enc.get("player_tile", cfg.get("player_start_tile", 7)))))
	var wp_override: String = str(battle_opts.get("weather_pool_override", ""))
	st.weather_pool_id = wp_override if wp_override != "" else str(enc.get("weather_pool", "zone_1"))

	var goal_dict: Dictionary = {}
	var opt_obj: Variant = battle_opts.get("objective", null)
	if typeof(opt_obj) == TYPE_DICTIONARY and not (opt_obj as Dictionary).is_empty():
		goal_dict = opt_obj as Dictionary
	else:
		var enc_obj: Variant = enc.get("objective", null)
		if typeof(enc_obj) == TYPE_DICTIONARY:
			goal_dict = enc_obj as Dictionary
	var gtype: String = str(goal_dict.get("type", "defeat_all"))
	st.goal_type = "survive_turns" if gtype == "survive_turns" else "defeat_all"
	st.goal_turns = maxi(0, int(roundf(float(goal_dict.get("turns", 0)))))
	st.survive_cleared_notified = false

	var enc_tier: String = str(enc.get("tier", "normal"))
	var enemy_hp_mult: int = int(battle_opts.get("enemy_hp_mult_pct", 100))
	var boss_hp_mult: int = int(battle_opts.get("boss_hp_mult_pct", enemy_hp_mult))
	st.enemy_dmg_mult_pct = int(battle_opts.get("enemy_dmg_mult_pct", 100))
	var elite_sh_bonus: int = int(battle_opts.get("elite_shield_bonus", 0))
	var start_ov: int = int(battle_opts.get("start_overload", 0))
	if start_ov > 0:
		st.overload = clampi(start_ov, 0, 9500)

	# Spawn enemies
	for ent_raw: Variant in (enc.get("enemies", []) as Array):
		var ent: Dictionary = ent_raw as Dictionary
		var eid: String = str(ent.get("enemy_id", ""))
		var edef: Dictionary = gd.get_enemy(eid)
		var base_hp: int = int(roundf(float(edef.get("hp", 1000))))
		var hp_pct: int = boss_hp_mult if eid.begins_with("boss_") else enemy_hp_mult
		var hp_val: int = maxi(50, int(floor(float(base_hp * hp_pct) / 100.0)))
		var sh_val: int = int(roundf(float(edef.get("shield", 0))))
		if enc_tier == "elite" and elite_sh_bonus > 0:
			sh_val += elite_sh_bonus
		var uid: int = st.next_entity_uid
		st.next_entity_uid += 1
		var enemy_inst: Dictionary = {
			"uid": uid,
			"enemy_id": eid,
			"name": str(edef.get("name", eid)),
			"hp": hp_val,
			"max_hp": hp_val,
			"shield": sh_val,
			"size_tiles": int(roundf(float(edef.get("size_tiles", 1)))),
			"tile": int(roundf(float(ent.get("tile", 3)))),
			"weak": str(edef.get("weak", "")),
			"resist": str(edef.get("resist", "")),
			"action_index": 0,
			"statuses": {},
			"displaced_this_turn": false,
			"locked_tiles": [] as Array[int],
			"planned_pursuit": false,
			"planned_pursuit_dest": -1,
			"planned_pursuit_steps": 0,
			"planned_pursuit_shield": 0,
			"alive": true,
		}
		st.enemies.append(enemy_inst)

	# Spawn obstacles
	for obs_raw: Variant in (enc.get("obstacles", []) as Array):
		var obs: Dictionary = obs_raw as Dictionary
		var oid: String = str(obs.get("obstacle_id", ""))
		var odef: Dictionary = gd.get_obstacle(oid)
		var uid: int = st.next_entity_uid
		st.next_entity_uid += 1
		st.obstacles.append({
			"uid": uid,
			"obstacle_id": oid,
			"tile": int(roundf(float(obs.get("tile", 5)))),
			"hp": int(roundf(float(odef.get("hp", 400)))),
			"turns": int(roundf(float(odef.get("default_turns", 4)))),
			"alive": true,
		})

	# Opening gravity wells module
	if st.has_module("opening_wells"):
		for e: Dictionary in st.enemies:
			for ft: int in GridSystem.enemy_footprint(st, e):
				GridSystem.place_tile(st, ft, "gravity_well", 2, engine, false)

	# Build deck
	var source_deck: Array = deck_overrides if not deck_overrides.is_empty() else (core.get("starter_deck", []) as Array)
	for entry: Variant in source_deck:
		var cid: String = ""
		var muts: Array[String] = []
		if typeof(entry) == TYPE_STRING:
			cid = str(entry)
		elif typeof(entry) == TYPE_DICTIONARY:
			var d: Dictionary = entry as Dictionary
			cid = str(d.get("card_id", ""))
			for mv: Variant in (d.get("mutations", []) as Array):
				muts.append(str(mv))
		engine._create_card_instance(cid, muts, st.draw_pile)
	var start_res: int = int(battle_opts.get("start_residue_count", 0))
	for _ri: int in range(start_res):
		engine._create_card_instance("overheat_residue", [] as Array[String], st.draw_pile)
	st.rng.shuffle_array(st.draw_pile)

	# Init weather queue
	engine._refill_weather_bag()
	st.turn = 1
	engine.start_turn()
	return engine


func _create_card_instance(card_id: String, mutations: Array[String], dest: Array[CardInstance]) -> CardInstance:
	var ci: CardInstance = CardInstance.new(state.next_instance_id, card_id, mutations)
	state.next_instance_id += 1
	state.total_cards_created += 1
	dest.append(ci)
	return ci


func _refill_weather_bag() -> void:
	var pool: Dictionary = state.gd.zone_pools.get(state.weather_pool_id, {}) as Dictionary
	var bag_size: int = int(roundf(float(state.gd.weather_config.get("bag_size", 12))))
	var bag: Array[String] = []
	for _i: int in range(bag_size):
		var picked: String = state.rng.pick_weighted(pool)
		if picked != "":
			bag.append(picked)
	if bag.is_empty():
		bag.append("calm")
	state.rng.shuffle_array(bag)
	for w: String in bag:
		state.weather_queue.append(w)


func start_turn() -> void:
	if state.result != "ongoing":
		return
	state.phase = "start"

	# 1. Advance weather queue
	if state.weather_lock_turns > 0:
		state.weather_lock_turns -= 1
	else:
		if state.weather_overclock_turns > 0:
			state.weather_overclock_turns -= 1
			if state.weather_overclock_turns <= 0:
				state.weather_overclock_id = ""
		if state.secondary_weather_turns > 0:
			state.secondary_weather_turns -= 1
			if state.secondary_weather_turns <= 0:
				state.secondary_weather_id = ""
		while state.weather_queue.size() < 5:
			_refill_weather_bag()
		var next_w: String = state.weather_queue.pop_front() as String
		state.current_weather_id = next_w
		state.logs.append("T%d WEATHER %s" % [state.turn, next_w])

	# 2. Settle ground tile effects
	_settle_ground_tiles_turn_start()
	_check_battle_end()
	if state.result != "ongoing":
		return

	# 3. Execute orbital summons
	_execute_summons()
	_check_battle_end()
	if state.result != "ongoing":
		return

	# 4. Reset per-turn flags and lift overdrive shield block
	state.shifted_this_turn = false
	state.shifts_count_this_turn = 0
	state.active_phase_bonus = ""
	state.phase_bonus_charges = 0
	state.phase_bonus_mult = 1
	state.phase_collision_mult_pct = 100
	state.played_element_counts = {}
	state.next_cost_minus = 0
	state.next_cost_scope_filter = ""
	state.next_damage_bonus_pct = 0
	state.next_damage_scope_filter = ""
	state.catapult_triggered_this_turn = false
	state.prism_free_shift_used = false
	state.prism_draw_triggers_this_turn = 0
	state.collision_refund_used = 0
	state.phase_cap_used = 0
	state.grav_light_used = false
	state.kinetic_refund_used = 0
	state.shield_blocked_until_turn_start = false
	for ci: CardInstance in state.hand:
		ci.temp_cost_delta = 0
	for e: Dictionary in state.enemies:
		e["displaced_this_turn"] = false

	# 5. Restore EP + capacitor release + emp_field player DEBUFF
	var weather: Dictionary = state.get_effective_weather_dict()
	var ep_delta: int = int(roundf(float(weather.get("ep_delta", 0))))
	var emp_ep_penalty: int = 0
	var p_tile_te: Dictionary = state.tile_effects[state.player_tile]
	if str(p_tile_te.get("kind", "")) == "emp_field":
		var emp_def: Dictionary = state.gd.get_tile("emp_field")
		emp_ep_penalty = int(roundf(float(emp_def.get("ep_penalty", 1))))
		var emp_vuln: int = int(roundf(float(emp_def.get("vuln_pct", 20))))
		_add_status(state.player_statuses, "emp_vuln", emp_vuln, 1, false)
		state.logs.append("TILE_EMP_PLAYER ep-%d vuln+%d%%" % [emp_ep_penalty, emp_vuln])
		state.push_visual_event({ "type": "emp_debuff", "tile": state.player_tile, "ep_penalty": emp_ep_penalty, "vuln_pct": emp_vuln })
	state.ep = maxi(1, state.ep_max + ep_delta - emp_ep_penalty)
	if state.capacitor_turns > 0:
		if state.capacitor_turns == 1:
			var released: int = int(floor(float(state.capacitor_stored_ep * state.capacitor_bonus_pct) / 100.0))
			state.ep += released
			state.logs.append("CAPACITOR_RELEASE +%d EP" % released)
			state.capacitor_stored_ep = 0
			state.capacitor_turns = 0
		else:
			state.capacitor_turns -= 1

	# 6. Draw cards
	var cfg: Dictionary = state.gd.run_config
	var draw_n: int = int(roundf(float(cfg.get("draw_turn_1", 5)))) if state.turn == 1 else int(roundf(float(cfg.get("draw_per_turn", 3))))
	draw_n += int(roundf(float(weather.get("bonus_draw", 0))))
	draw_cards(draw_n)

	# 7. Pending overdrive triggered during enemy turn fires now
	if state.pending_overdrive and not state.in_overdrive:
		state.pending_overdrive = false
		_trigger_overdrive()

	# 8. Lock enemy turn intents (melee attack vs 2D pursuit telegraph consistency)
	refresh_enemy_turn_intents()

	_check_battle_end()
	if state.result == "ongoing":
		state.phase = "player"


## Computes each alive enemy's committed turn intent (normal attack vs melee pursuit).
## Called at turn start so telegraphs and enemy execution match strictly.
func refresh_enemy_turn_intents() -> void:
	for e: Dictionary in state.get_alive_enemies():
		var edef: Dictionary = state.gd.get_enemy(str(e.get("enemy_id", "")))
		var acts: Array = edef.get("actions", []) as Array
		if acts.is_empty():
			e["planned_pursuit"] = false
			e["planned_pursuit_dest"] = -1
			e["planned_pursuit_steps"] = 0
			e["planned_pursuit_shield"] = 0
			continue
		var act: Dictionary = acts[int(e.get("action_index", 0)) % acts.size()] as Dictionary
		if GridSystem.should_enemy_plan_pursuit(state, e, act):
			var p_steps: int = GridSystem.get_enemy_pursuit_steps(state, e, act)
			var p_shield: int = GridSystem.get_enemy_pursuit_shield(state, e, act)
			var path: Array[int] = GridSystem.compute_pursuit_path(state, e, p_steps)
			e["planned_pursuit"] = true
			e["planned_pursuit_steps"] = p_steps
			e["planned_pursuit_shield"] = p_shield
			e["planned_pursuit_dest"] = path[path.size() - 1] if not path.is_empty() else -1
		else:
			e["planned_pursuit"] = false
			e["planned_pursuit_dest"] = -1
			e["planned_pursuit_steps"] = 0
			e["planned_pursuit_shield"] = 0


func _settle_ground_tiles_turn_start() -> void:
	var spread_targets: Array[int] = []
	for t: int in range(state.grid_size):
		var te: Dictionary = state.tile_effects[t]
		var kind: String = str(te.get("kind", ""))
		if kind == "":
			continue

		if kind == "lava":
			for n: int in GridSystem.neighbors4(state, t):
				spread_targets.append(n)

		if kind == "singularity_well":
			# Pull 4-neighbour enemies 1 tile toward t
			_pull_adjacent_enemies_toward(t, 1)

		var occ: Dictionary = state.get_entity_at_tile(t)
		var occ_kind: String = str(occ.get("kind", ""))
		var occ_uid: int = int(occ.get("uid", -1))

		var fire_dmg: int = 0
		if kind == "fire" or kind == "lava":
			fire_dmg = int(te.get("dot_dmg", 400))
		if bool(te.get("molten_cage", false)):
			var base_f: int = maxi(fire_dmg, int(te.get("fire_dot_dmg", 400)))
			fire_dmg = base_f + int(te.get("cage_bonus_dmg", 0))
			te["cage_bonus_dmg"] = int(te.get("cage_bonus_dmg", 0)) + 200

		var well_dmg: int = 0
		if kind == "singularity_well":
			var w: Dictionary = state.get_effective_weather_dict()
			well_dmg = 400 + int(roundf(float(w.get("well_dmg_bonus", 0))))

		if occ_kind == "enemy":
			if fire_dmg > 0:
				deal_direct_damage_to_enemy(occ_uid, fire_dmg, true, "tile_fire")
			if well_dmg > 0:
				deal_direct_damage_to_enemy(occ_uid, well_dmg, true, "singularity_well")
			if state.starter_core_id == "singularity" and (kind == "gravity_well" or kind == "singularity_well"):
				var e_well: Dictionary = state.get_enemy_by_uid(occ_uid)
				if not e_well.is_empty() and bool(e_well.get("alive", false)):
					var w_sts: Dictionary = e_well.get("statuses", {}) as Dictionary
					_add_status(w_sts, "collapse", 1, 99, true)
					var col_d: Dictionary = w_sts["collapse"] as Dictionary
					col_d["value"] = mini(4, int(col_d.get("value", 1)))
					e_well["statuses"] = w_sts
		elif occ_kind == "player" and fire_dmg > 0:
			_apply_hazard_to_player(fire_dmg)

	for st_idx: int in spread_targets:
		if st_idx >= 0 and st_idx < state.grid_size and str(state.tile_effects[st_idx].get("kind", "")) == "":
			GridSystem.place_tile(state, st_idx, "fire", 2, self, false)


func _execute_summons() -> void:
	for s: Dictionary in state.summons:
		var sid: String = str(s.get("summon_id", ""))
		var alive: Array[Dictionary] = state.get_alive_enemies()
		if alive.is_empty():
			return
		if sid == "ember_furnace":
			for e: Dictionary in alive:
				_apply_burn(e, 200, 1)
			state.logs.append("SUMMON ember_furnace")
		elif sid == "sentry_drone":
			var nearest: Dictionary = _find_nearest_enemy(alive)
			var nuid: int = int(nearest.get("uid", -1))
			deal_direct_damage_to_enemy(nuid, 400, false, "sentry_drone")
			var n_ref: Dictionary = state.get_enemy_by_uid(nuid)
			if not n_ref.is_empty() and bool(n_ref.get("alive", false)):
				var n_dir: Vector2i = GridSystem.direction_away(state, state.player_tile, GridSystem.enemy_closest_tile(state, n_ref, state.player_tile))
				GridSystem.displace_unit_dir(state, "enemy", nuid, n_dir, 1, self)
			state.logs.append("SUMMON sentry_drone")
		elif sid == "gravity_beacon":
			for e: Dictionary in alive:
				_add_status(e.get("statuses", {}) as Dictionary, "weaken", 1, 1, false)
			state.logs.append("SUMMON gravity_beacon")


func _find_nearest_enemy(alive: Array[Dictionary]) -> Dictionary:
	var best: Dictionary = alive[0]
	var best_d: int = 999
	for e: Dictionary in alive:
		var d: int = GridSystem.enemy_distance_to_tile(state, e, state.player_tile)
		if d < best_d:
			best_d = d
			best = e
	return best


func draw_cards(count: int) -> int:
	var hand_cap: int = int(roundf(float(state.gd.run_config.get("hand_cap", 10))))
	var drawn: int = 0
	for _i: int in range(count):
		if state.hand.size() >= hand_cap:
			break
		if state.draw_pile.is_empty():
			if state.discard_pile.is_empty():
				break
			while not state.discard_pile.is_empty():
				var card_item: CardInstance = state.discard_pile.pop_back() as CardInstance
				state.draw_pile.append(card_item)
			state.rng.shuffle_array(state.draw_pile)
		var top: CardInstance = state.draw_pile.pop_back() as CardInstance
		state.hand.append(top)
		drawn += 1
	return drawn


func get_shift_ep_cost() -> int:
	var base_cost: int = int(roundf(float(state.gd.elements_config.get("shift_ep_cost", 1))))
	var weather: Dictionary = state.get_effective_weather_dict()
	var w_override: int = int(roundf(float(weather.get("shift_ep_cost_override", -1))))
	if w_override >= 0:
		return w_override
	if state.starter_core_id == "phase_prism" and not state.prism_free_shift_used:
		return 0
	return base_cost


func can_shift_element(target_element: String, free_override: bool = false) -> Dictionary:
	if state.result != "ongoing" or state.phase != "player":
		return { "ok": false, "reason": "not_player_phase" }
	if not state.gd.elements.has(target_element):
		return { "ok": false, "reason": "invalid_element" }
	if target_element == state.current_element:
		return { "ok": false, "reason": "same_element" }
	if state.element_lock_turns > 0:
		return { "ok": false, "reason": "element_locked" }
	var cost: int = 0 if free_override else get_shift_ep_cost()
	if state.ep < cost:
		return { "ok": false, "reason": "not_enough_ep" }
	return { "ok": true, "cost": cost }


func shift_element(target_element: String, free_override: bool = false, double_bonus: bool = false) -> Dictionary:
	var chk: Dictionary = can_shift_element(target_element, free_override)
	if not bool(chk.get("ok", false)):
		return chk
	var cost: int = int(chk.get("cost", 0))
	state.ep -= cost
	if state.starter_core_id == "phase_prism" and not state.prism_free_shift_used and not free_override:
		state.prism_free_shift_used = true

	state.previous_element = state.current_element
	state.current_element = target_element
	state.shifted_this_turn = true
	state.shifts_count_this_turn += 1
	state.stats_shifts += 1

	var weather: Dictionary = state.get_effective_weather_dict()
	var w_mult: int = int(roundf(float(weather.get("phase_bonus_mult", 1))))
	var bonus_mult: int = w_mult * (2 if double_bonus else 1)
	state.phase_bonus_mult = bonus_mult
	state.phase_bonus_charges = 1

	if target_element == "kinetic":
		state.active_phase_bonus = "momentum"
		state.phase_collision_mult_pct = 200
	elif target_element == "thermal":
		state.active_phase_bonus = "flare"
		for e: Dictionary in state.get_alive_enemies():
			var sts: Dictionary = e.get("statuses", {}) as Dictionary
			if sts.has("burn"):
				var bd: Dictionary = sts["burn"] as Dictionary
				var tick_dmg: int = int(bd.get("value", 0)) * bonus_mult
				deal_direct_damage_to_enemy(int(e.get("uid", -1)), tick_dmg, true, "flare_burn_tick")
	elif target_element == "gravity":
		state.active_phase_bonus = "collapse_shift"
		for t: int in range(state.grid_size):
			var te: Dictionary = state.tile_effects[t]
			var tk: String = str(te.get("kind", ""))
			if tk == "gravity_well" or tk == "singularity_well":
				_pull_adjacent_enemies_toward(t, bonus_mult)

	# Core passive: phase_prism
	if state.starter_core_id == "phase_prism" and state.prism_draw_triggers_this_turn < 2:
		state.prism_draw_triggers_this_turn += 1
		var form_cards: Array[CardInstance] = []
		for ci: CardInstance in state.hand:
			var cdef: Dictionary = state.gd.get_card(ci.card_id)
			if str(cdef.get("scope", "")) == "form":
				form_cards.append(ci)
		if not form_cards.is_empty():
			var idx: int = state.rng.randi_range(0, form_cards.size() - 1)
			var chosen: CardInstance = form_cards[idx]
			chosen.temp_cost_delta -= 1
		draw_cards(1)

	# Module: phase_capacitor
	if state.has_module("phase_capacitor") and state.phase_cap_used < 2:
		state.phase_cap_used += 1
		state.ep += 1
		draw_cards(1)

	# Weather: prism_aurora draw on shift
	var w_draw_on_shift: int = int(roundf(float(weather.get("draw_on_shift", 0))))
	if w_draw_on_shift > 0:
		draw_cards(w_draw_on_shift)

	state.logs.append("SHIFT %s->%s (cost %d, mult %d)" % [state.previous_element, state.current_element, cost, bonus_mult])
	state.push_visual_event({
		"type": "shift",
		"from": state.previous_element,
		"to": state.current_element,
		"bonus": state.active_phase_bonus,
		"tile": state.player_tile,
	})
	_check_battle_end()
	return { "ok": true, "cost": cost, "phase_bonus": state.active_phase_bonus }


func drain_visual_events() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ev: Dictionary in state.visual_events:
		out.append(ev)
	state.visual_events.clear()
	return out


func get_effective_card_cost(inst: CardInstance) -> int:
	var cdef: Dictionary = state.gd.get_card(inst.card_id)
	var cost: int = int(roundf(float(cdef.get("cost", 0)))) + inst.temp_cost_delta
	if inst.has_mutation("lightweight"):
		cost -= 1
	if inst.has_mutation("phase_zero") and state.shifted_this_turn:
		cost -= 1
	if state.in_overdrive:
		cost -= int(roundf(float(state.gd.run_config.get("overdrive_cost_minus", 1))))
	var scope: String = str(cdef.get("scope", "universal"))
	var elem: String = str(cdef.get("element", ""))
	if state.has_module("grav_light_core") and not state.grav_light_used and scope == "element" and elem == "gravity":
		cost -= 1
	if state.next_cost_minus > 0 and _matches_scope_filter(cdef, state.next_cost_scope_filter):
		cost -= state.next_cost_minus
	return maxi(0, cost)


func can_play_card(instance_id: int, target_info: Dictionary = {}) -> Dictionary:
	if state.result != "ongoing" or state.phase != "player":
		return { "ok": false, "reason": "not_player_phase" }
	var inst: CardInstance = state.get_card_in_hand(instance_id)
	if inst == null:
		return { "ok": false, "reason": "card_not_in_hand" }
	var cdef: Dictionary = state.gd.get_card(inst.card_id)
	var scope: String = str(cdef.get("scope", "universal"))
	var elem: String = str(cdef.get("element", ""))
	if scope == "element" and elem != state.current_element:
		return { "ok": false, "reason": "wrong_element" }
	var cost: int = get_effective_card_cost(inst)
	if state.ep < cost:
		return { "ok": false, "reason": "not_enough_ep" }

	if bool(cdef.get("needs_target", false)):
		var range_band: String = str(cdef.get("range", "global"))
		var target_kind: String = _infer_card_target_kind(cdef)
		if target_kind == "enemy":
			var euid: int = int(target_info.get("enemy_uid", -1))
			var e: Dictionary = state.get_enemy_by_uid(euid)
			if e.is_empty() or not bool(e.get("alive", false)):
				return { "ok": false, "reason": "invalid_enemy_target" }
			if not GridSystem.is_in_range(state, range_band, int(e.get("tile", 0)), int(e.get("size_tiles", 1))):
				return { "ok": false, "reason": "out_of_range" }
		elif target_kind == "tile":
			var tidx: int = int(target_info.get("tile", -1))
			if tidx < 0 or tidx >= state.grid_size:
				return { "ok": false, "reason": "invalid_tile" }
		elif target_kind == "empty_tile":
			var etidx: int = int(target_info.get("tile", -1))
			if etidx < 0 or etidx >= state.grid_size or not state.get_entity_at_tile(etidx).is_empty():
				return { "ok": false, "reason": "tile_occupied" }
		elif target_kind == "move_tile":
			var anchor_st: Dictionary = state.player_statuses.get("anchor_self", {}) as Dictionary
			if int(anchor_st.get("turns", 0)) > 0:
				return { "ok": false, "reason": "player_anchored" }
			var mtidx: int = int(target_info.get("tile", -1))
			var max_st: int = _get_move_to_tile_max_steps(cdef)
			if mtidx < 0 or mtidx >= state.grid_size:
				return { "ok": false, "reason": "invalid_tile" }
			if not state.get_entity_at_tile(mtidx).is_empty():
				return { "ok": false, "reason": "tile_occupied" }
			var mdist: int = GridSystem.manhattan(state, state.player_tile, mtidx)
			if mdist < 1 or mdist > max_st:
				return { "ok": false, "reason": "out_of_range" }
	return { "ok": true, "cost": cost }


func play_card(instance_id: int, target_info: Dictionary = {}) -> Dictionary:
	var chk: Dictionary = can_play_card(instance_id, target_info)
	if not bool(chk.get("ok", false)):
		return chk
	var inst: CardInstance = state.get_card_in_hand(instance_id)
	var cdef: Dictionary = state.gd.get_card(inst.card_id)
	var cost: int = int(chk.get("cost", 0))

	# Atomic commit: pay cost and move hand -> limbo
	state.ep -= cost
	var scope: String = str(cdef.get("scope", "universal"))
	var elem: String = str(cdef.get("element", ""))
	if state.has_module("grav_light_core") and not state.grav_light_used and scope == "element" and elem == "gravity":
		state.grav_light_used = true
	if state.next_cost_minus > 0 and _matches_scope_filter(cdef, state.next_cost_scope_filter):
		state.next_cost_minus = 0
		state.next_cost_scope_filter = ""

	state.hand.erase(inst)
	state.limbo.append(inst)
	state.stats_cards_played += 1

	var resolved_elem: String = state.current_element if scope != "universal" else "universal"
	if resolved_elem != "universal":
		var prev_cnt: int = int(state.played_element_counts.get(resolved_elem, 0))
		state.played_element_counts[resolved_elem] = prev_cnt + 1

	# Assemble FIFO op list
	var assembled: Array[Dictionary] = []
	if inst.has_mutation("overclocked"):
		assembled.append({ "op": "add_overload", "value": 2000 })

	var has_dual_op: bool = false
	for op_raw: Variant in (cdef.get("ops", []) as Array):
		var od: Dictionary = (op_raw as Dictionary).duplicate(true)
		if str(od.get("op", "")) == "dual_element_resolve":
			has_dual_op = true
		assembled.append(od)

	if scope == "form":
		var by_e: Dictionary = cdef.get("by_element", {}) as Dictionary
		if has_dual_op and state.shifted_this_turn and state.previous_element != "" and state.previous_element != state.current_element:
			var prev_branch: Dictionary = by_e.get(state.previous_element, {}) as Dictionary
			for bop_raw: Variant in (prev_branch.get("ops", []) as Array):
				assembled.append((bop_raw as Dictionary).duplicate(true))
		var cur_branch: Dictionary = by_e.get(state.current_element, {}) as Dictionary
		for cop_raw: Variant in (cur_branch.get("ops", []) as Array):
			assembled.append((cop_raw as Dictionary).duplicate(true))

	if state.is_critical() and cdef.has("critical_ops"):
		for crop_raw: Variant in (cdef.get("critical_ops", []) as Array):
			assembled.append((crop_raw as Dictionary).duplicate(true))

	var target_euid: int = int(target_info.get("enemy_uid", -1))
	if inst.has_mutation("pyro_coat") and target_euid != -1:
		assembled.append({ "op": "place_tile", "tile_id": "fire", "turns": 2, "target": "enemy_tile" })
	if inst.has_mutation("well_coat") and target_euid != -1:
		assembled.append({ "op": "place_tile", "tile_id": "gravity_well", "turns": 2, "target": "enemy_tile" })
	if inst.has_mutation("impact_boost") and target_euid != -1:
		assembled.append({ "op": "push", "value": 1, "target": "enemy" })

	if inst.has_mutation("echo"):
		var echo_copy: Array[Dictionary] = []
		for od: Dictionary in assembled:
			echo_copy.append(od.duplicate(true))
		for od2: Dictionary in echo_copy:
			assembled.append(od2)

	# Card damage multiplier from mutations & retain
	var card_mult_pct: int = 100
	if inst.has_mutation("overclocked"):
		card_mult_pct = int(floor(float(card_mult_pct * 180) / 100.0))
	if inst.has_mutation("lightweight"):
		card_mult_pct = int(floor(float(card_mult_pct * 85) / 100.0))
	if inst.has_mutation("charged_retain") and inst.retain_turns > 0:
		card_mult_pct = int(floor(float(card_mult_pct * (100 + inst.retain_turns * 40)) / 100.0))

	var ctx: Dictionary = {
		"source_card": inst,
		"card_def": cdef,
		"scope": scope,
		"element": resolved_elem,
		"target_enemy_uid": target_euid,
		"target_tile": int(target_info.get("tile", -1)),
		"player_prev_tile": state.player_tile,
		"card_dmg_mult_pct": card_mult_pct,
		"attack_consumed_buffs": false,
	}

	state.logs.append("PLAY %s (cost %d, elem %s)" % [inst.card_id, cost, resolved_elem])
	run_op_queue(assembled, ctx)

	# Weather overload_per_play (skip if cold_snap cools)
	var weather: Dictionary = state.get_effective_weather_dict()
	var w_ov: int = int(roundf(float(weather.get("overload_per_play", 0))))
	if w_ov != 0:
		add_overload(w_ov)

	# Move limbo -> exhaust or discard
	inst.retain_turns = 0
	inst.temp_cost_delta = 0
	state.limbo.erase(inst)
	if bool(cdef.get("exhaust", false)):
		state.exhaust_pile.append(inst)
	else:
		state.discard_pile.append(inst)

	_check_battle_end()
	return { "ok": true, "cost": cost }


func run_op_queue(queue: Array[Dictionary], ctx: Dictionary) -> int:
	var max_steps: int = int(roundf(float(state.gd.run_config.get("max_queue_steps", 100))))
	var steps: int = 0
	while not queue.is_empty():
		if state.player_hp <= 0:
			state.result = "defeat"
			state.phase = "defeat"
			queue.clear()
			break
		if steps >= max_steps:
			queue.clear()
			state.logs.append("TRIGGER_LOOP_CAP max=%d" % max_steps)
			break
		var op_dict: Dictionary = queue.pop_front() as Dictionary
		steps += 1
		_execute_single_op(op_dict, ctx, queue)
	return steps


func _execute_single_op(op_dict: Dictionary, ctx: Dictionary, queue: Array[Dictionary]) -> void:
	var op_name: String = str(op_dict.get("op", ""))
	var source_card: CardInstance = ctx.get("source_card") as CardInstance
	var scope: String = str(ctx.get("scope", "universal"))
	var elem: String = str(ctx.get("element", "universal"))
	var target_euid: int = int(ctx.get("target_enemy_uid", -1))

	if op_name == "loop_test":
		queue.append(op_dict.duplicate(true))
		return

	if op_name == "damage":
		var targets: Array[Dictionary] = _resolve_enemy_targets(str(op_dict.get("target", "enemy")), target_euid)
		var hits: int = maxi(1, int(roundf(float(op_dict.get("hits", 1)))))
		var base_dmg: int = int(roundf(float(op_dict.get("value", 0))))
		var per_elem_bonus: int = int(roundf(float(op_dict.get("bonus_per_element_played", 0))))
		if per_elem_bonus > 0 and elem != "universal":
			var played_n: int = maxi(0, int(state.played_element_counts.get(elem, 1)) - 1)
			base_dmg += per_elem_bonus * played_n

		var consume_buff: bool = not bool(ctx.get("attack_consumed_buffs", false))
		var buff_pct: int = 100
		if consume_buff and state.next_damage_bonus_pct > 0 and _matches_scope_filter(ctx.get("card_def", {}) as Dictionary, state.next_damage_scope_filter):
			buff_pct += state.next_damage_bonus_pct
			state.next_damage_bonus_pct = 0
			state.next_damage_scope_filter = ""
		var ignore_sh: bool = bool(op_dict.get("ignore_shield", false))
		if state.active_phase_bonus == "collapse_shift" and state.phase_bonus_charges > 0 and scope != "universal":
			ignore_sh = true
			state.phase_bonus_charges -= 1
			state.active_phase_bonus = ""
		var flare_fire: bool = false
		if state.active_phase_bonus == "flare" and state.phase_bonus_charges > 0 and scope != "universal":
			flare_fire = true
			state.phase_bonus_charges -= 1
			state.active_phase_bonus = ""
		ctx["attack_consumed_buffs"] = true

		for e: Dictionary in targets:
			for _h: int in range(hits):
				if not bool(e.get("alive", false)):
					break
				var eid_uid: int = int(e.get("uid", -1))
				var local_base: int = base_dmg
				var sts: Dictionary = e.get("statuses", {}) as Dictionary
				var cond_pct: int = 100
				if op_dict.has("bonus_if_burning_pct") and sts.has("burn"):
					cond_pct += int(roundf(float(op_dict.get("bonus_if_burning_pct", 0))))
				if op_dict.has("bonus_if_no_shield_pct") and int(e.get("shield", 0)) <= 0:
					cond_pct += int(roundf(float(op_dict.get("bonus_if_no_shield_pct", 0))))
				if op_dict.has("bonus_if_displaced_pct") and bool(e.get("displaced_this_turn", false)):
					cond_pct += int(roundf(float(op_dict.get("bonus_if_displaced_pct", 0))))
				if op_dict.has("bonus_if_in_well_pct") and GridSystem.is_enemy_in_well(state, e):
					cond_pct += int(roundf(float(op_dict.get("bonus_if_in_well_pct", 0))))
				var card_m: int = int(ctx.get("card_dmg_mult_pct", 100))
				var final_dmg: int = compute_damage(e, local_base, scope, elem, buff_pct, cond_pct, card_m)
				deal_calculated_damage_to_enemy(eid_uid, final_dmg, int(roundf(float(op_dict.get("pierce_pct", 0)))), 0, ignore_sh, elem)
			if flare_fire and bool(e.get("alive", false)):
				GridSystem.place_tile(state, int(e.get("tile", 0)), "fire", 2, self, true)
		return

	if op_name == "shield":
		gain_player_shield(int(roundf(float(op_dict.get("value", 0)))))
		return

	if op_name == "dodge":
		state.player_dodge += int(roundf(float(op_dict.get("value", 1))))
		return

	if op_name == "heal":
		if op_dict.has("percent"):
			var pct: int = int(roundf(float(op_dict.get("percent", 0))))
			state.player_hp = mini(state.player_max_hp, state.player_hp + int(floor(float(state.player_max_hp * pct) / 100.0)))
		else:
			state.player_hp = mini(state.player_max_hp, state.player_hp + int(roundf(float(op_dict.get("value", 0)))))
		return

	if op_name == "gain_ep":
		state.ep += int(roundf(float(op_dict.get("value", 0))))
		return

	if op_name == "draw":
		draw_cards(int(roundf(float(op_dict.get("value", 0)))))
		return

	if op_name == "next_cost_minus":
		state.next_cost_minus += int(roundf(float(op_dict.get("value", 0))))
		state.next_cost_scope_filter = str(op_dict.get("scope_filter", "any"))
		return

	if op_name == "next_damage_bonus_pct":
		state.next_damage_bonus_pct += int(roundf(float(op_dict.get("value", 0))))
		state.next_damage_scope_filter = str(op_dict.get("scope_filter", "any"))
		return

	if op_name == "capacitor_arm":
		state.capacitor_turns = int(roundf(float(op_dict.get("turns", 2))))
		state.capacitor_bonus_pct = int(roundf(float(op_dict.get("bonus_pct", 100))))
		return

	if op_name == "add_overload":
		add_overload(int(roundf(float(op_dict.get("value", 0)))))
		return

	if op_name == "vent_overload":
		var mode: String = str(op_dict.get("mode", "shield"))
		var ratio: int = int(roundf(float(op_dict.get("ratio_pct", 25))))
		var amt: int = int(floor(float(state.overload * ratio) / 100.0))
		state.overload = 0
		if mode == "shield":
			gain_player_shield(amt)
		elif mode == "damage":
			var te: Dictionary = state.get_enemy_by_uid(target_euid)
			if not te.is_empty() and bool(te.get("alive", false)) and amt > 0:
				deal_calculated_damage_to_enemy(target_euid, amt, 0, 0, false, "universal")
		elif mode == "ep":
			state.ep += amt
		return

	if op_name == "self_damage":
		_apply_self_damage(int(roundf(float(op_dict.get("value", 0)))), bool(op_dict.get("ignore_shield", true)))
		return

	if op_name == "shift_element":
		var target_el: String = str(op_dict.get("element", "next"))
		if target_el == "next":
			var order: Array[String] = state.gd.element_order
			var cur_idx: int = order.find(state.current_element)
			target_el = order[(cur_idx + 1) % order.size()]
		shift_element(target_el, bool(op_dict.get("free", false)), bool(op_dict.get("double_bonus", false)))
		return

	if op_name == "dual_element_resolve":
		# Handled during op assembly in play_card
		return

	if op_name == "move_self":
		var d: int = int(roundf(float(op_dict.get("delta", 0))))
		if d != 0:
			var mv_dir: Vector2i = _resolve_move_self_dir(str(op_dict.get("direction", "")), d)
			var moved: int = GridSystem.displace_unit_dir(state, "player", 0, mv_dir, absi(d), self, 0, source_card)
			if moved > 0 and state.has_module("thruster_boots"):
				gain_player_shield(300)
		return

	if op_name == "move_to_tile":
		var anchor_st2: Dictionary = state.player_statuses.get("anchor_self", {}) as Dictionary
		if int(anchor_st2.get("turns", 0)) > 0:
			state.logs.append("PLAYER_ANCHORED")
			return
		var dest_t: int = int(ctx.get("target_tile", -1))
		var max_st2: int = maxi(1, int(roundf(float(op_dict.get("max_steps", 2)))))
		if dest_t < 0 or dest_t >= state.grid_size or not state.get_entity_at_tile(dest_t).is_empty():
			return
		var step_d: int = GridSystem.manhattan(state, state.player_tile, dest_t)
		if step_d < 1 or step_d > max_st2:
			return
		var old_pt: int = state.player_tile
		var alive_pre: Array[Dictionary] = state.get_alive_enemies()
		var old_min_d: int = 999
		for ae: Dictionary in alive_pre:
			old_min_d = mini(old_min_d, GridSystem.enemy_distance_to_tile(state, ae, old_pt))
		state.player_tile = dest_t
		state.logs.append("MOVE_TO_TILE %d->%d" % [old_pt, dest_t])
		state.push_visual_event({ "type": "move", "kind": "player", "uid": 0, "from_tile": old_pt, "to_tile": dest_t })
		if state.has_module("thruster_boots"):
			gain_player_shield(300)
		var fwd_pct: int = int(roundf(float(op_dict.get("forward_bonus_dmg_pct", 0))))
		if fwd_pct > 0 and not alive_pre.is_empty():
			var new_min_d: int = 999
			for ae2: Dictionary in alive_pre:
				new_min_d = mini(new_min_d, GridSystem.enemy_distance_to_tile(state, ae2, dest_t))
			if new_min_d < old_min_d:
				state.next_damage_bonus_pct += fwd_pct
				state.next_damage_scope_filter = "any"
				state.logs.append("FORWARD_ADVANCE +%d%%" % fwd_pct)
				state.push_visual_event({ "type": "forward_bonus", "tile": dest_t, "pct": fwd_pct })
		return

	if op_name == "push" or op_name == "pull":
		var is_pull: bool = (op_name == "pull")
		var base_dist: int = int(roundf(float(op_dict.get("value", 1))))
		var weather: Dictionary = state.get_effective_weather_dict()
		var disp_mult: int = maxi(1, int(roundf(float(weather.get("displacement_mult", 1)))))
		var dist: int = base_dist * disp_mult
		if state.active_phase_bonus == "momentum" and state.phase_bonus_charges > 0:
			dist += state.phase_bonus_mult
			state.phase_bonus_charges -= 1
			state.active_phase_bonus = ""
		var targets: Array[Dictionary] = _resolve_enemy_targets(str(op_dict.get("target", "enemy")), target_euid)
		var forced_dir: Vector2i = GridSystem.direction_from_name(str(op_dict.get("direction", "")))
		# Keep chain order: push resolves far-to-near from the player, pull near-to-far.
		_sort_enemies_by_player_distance(targets, not is_pull)
		for e: Dictionary in targets:
			if not bool(e.get("alive", false)):
				continue
			var near_t: int = GridSystem.enemy_closest_tile(state, e, state.player_tile)
			var disp_dir: Vector2i = forced_dir
			if disp_dir == GridSystem.DIR_NONE:
				if is_pull:
					disp_dir = GridSystem.direction_toward(state, near_t, state.player_tile)
				else:
					disp_dir = GridSystem.direction_away(state, state.player_tile, near_t)
			if disp_dir == GridSystem.DIR_NONE:
				continue
			GridSystem.displace_unit_dir(state, "enemy", int(e.get("uid", -1)), disp_dir, dist, self, 0, source_card, is_pull)
		return

	if op_name == "pull_to_center":
		_execute_pull_to_center(op_dict, ctx, source_card)
		return

	if op_name == "spawn_obstacle":
		var oid: String = str(op_dict.get("obstacle_id", "force_wall"))
		var tidx: int = int(ctx.get("target_tile", -1))
		if tidx >= 0 and tidx < state.grid_size and state.get_entity_at_tile(tidx).is_empty():
			var odef: Dictionary = state.gd.get_obstacle(oid)
			var uid: int = state.next_entity_uid
			state.next_entity_uid += 1
			state.obstacles.append({
				"uid": uid,
				"obstacle_id": oid,
				"tile": tidx,
				"hp": int(roundf(float(odef.get("hp", 1200)))),
				"turns": int(roundf(float(op_dict.get("turns", odef.get("default_turns", 2))))),
				"alive": true,
			})
		return

	if op_name == "place_tile":
		var tile_id: String = str(op_dict.get("tile_id", "fire"))
		var turns: int = int(roundf(float(op_dict.get("turns", 2))))
		var tgt_mode: String = str(op_dict.get("target", "tile"))
		if tgt_mode == "tile":
			GridSystem.place_tile(state, int(ctx.get("target_tile", -1)), tile_id, turns, self, true)
		elif tgt_mode == "player_prev_tile":
			GridSystem.place_tile(state, int(ctx.get("player_prev_tile", state.player_tile)), tile_id, turns, self, true)
		elif tgt_mode == "enemy_tile":
			var e: Dictionary = state.get_enemy_by_uid(target_euid)
			if not e.is_empty():
				GridSystem.place_tile(state, int(e.get("tile", -1)), tile_id, turns, self, true)
		elif tgt_mode == "all_enemy_tiles":
			for e: Dictionary in state.get_alive_enemies():
				GridSystem.place_tile(state, int(e.get("tile", -1)), tile_id, turns, self, true)
		return

	if op_name == "apply_status":
		var st_name: String = str(op_dict.get("status", ""))
		var st_val: int = int(roundf(float(op_dict.get("value", 0))))
		var st_turns: int = int(roundf(float(op_dict.get("turns", 1))))
		var tgt_mode: String = str(op_dict.get("target", "enemy"))
		if tgt_mode == "player":
			_add_status(state.player_statuses, st_name, st_val, st_turns, false)
		else:
			var targets: Array[Dictionary] = _resolve_enemy_targets(tgt_mode, target_euid)
			for e: Dictionary in targets:
				if st_name == "burn":
					_apply_burn(e, st_val, st_turns)
				else:
					_add_status(e.get("statuses", {}) as Dictionary, st_name, st_val, st_turns, false)
		return

	if op_name == "detonate_burn":
		var mult_pct: int = int(roundf(float(op_dict.get("mult_pct", 100))))
		var targets: Array[Dictionary] = _resolve_enemy_targets(str(op_dict.get("target", "enemy")), target_euid)
		var w: Dictionary = state.get_effective_weather_dict()
		var is_oxy_weather: bool = (state.current_weather_id == "rich_oxygen" or state.weather_overclock_id == "hyper_oxygen")
		for e: Dictionary in targets:
			var sts: Dictionary = e.get("statuses", {}) as Dictionary
			if not sts.has("burn"):
				continue
			var bd: Dictionary = sts["burn"] as Dictionary
			var total_burn: int = int(bd.get("value", 0)) * int(bd.get("turns", 0))
			var det_dmg: int = int(floor(float(total_burn * mult_pct) / 100.0))
			var te: Dictionary = state.tile_effects[int(e.get("tile", 0))]
			if is_oxy_weather or str(te.get("kind", "")) == "oxygen":
				det_dmg *= 2
			if state.is_critical():
				var crit_r: int = int(roundf(float(state.gd.run_config.get("critical_reaction_bonus_pct", 50))))
				det_dmg = int(floor(float(det_dmg * (100 + crit_r)) / 100.0))
			if state.in_overdrive:
				det_dmg = int(floor(float(det_dmg * int(roundf(float(state.gd.run_config.get("overdrive_out_mult_pct", 200))))) / 100.0))
			sts.erase("burn")
			e["statuses"] = sts
			deal_direct_damage_to_enemy(int(e.get("uid", -1)), det_dmg, true, "detonate_burn")
			if int(roundf(float(w.get("deflagration_mult_pct", 100)))) > 100:
				state.stats_reactions += 1
		return

	if op_name == "spread_burn":
		var r_tiles: int = int(roundf(float(op_dict.get("range_tiles", 1))))
		var src_e: Dictionary = state.get_enemy_by_uid(target_euid)
		if src_e.is_empty():
			return
		var src_tile: int = int(src_e.get("tile", 0))
		var src_sts: Dictionary = src_e.get("statuses", {}) as Dictionary
		var b_val: int = 250
		var b_turns: int = 2
		if src_sts.has("burn"):
			var bd: Dictionary = src_sts["burn"] as Dictionary
			b_val = int(bd.get("value", 250))
			b_turns = int(bd.get("turns", 2))
		for other: Dictionary in state.get_alive_enemies():
			var ouid: int = int(other.get("uid", -1))
			if ouid == target_euid:
				continue
			if src_tile >= 0 and GridSystem.enemy_pair_distance(state, src_e, other) <= r_tiles:
				_apply_burn(other, b_val, b_turns)
		return

	if op_name == "strip_shield":
		var val: int = int(roundf(float(op_dict.get("value", 0))))
		var targets: Array[Dictionary] = _resolve_enemy_targets("all_enemies" if bool(op_dict.get("all", false)) else "enemy", target_euid)
		for e: Dictionary in targets:
			if val == -1:
				e["shield"] = 0
			else:
				e["shield"] = maxi(0, int(e.get("shield", 0)) - val)
		return

	if op_name == "rewrite_weather":
		var wid: String = str(op_dict.get("weather_id", "calm"))
		var slot_offset: int = int(roundf(float(op_dict.get("slot_offset", 0))))
		var turns: int = int(roundf(float(op_dict.get("turns", 2))))
		rewrite_weather(wid, slot_offset, turns, true)
		return

	if op_name == "lock_weather":
		state.weather_lock_turns += int(roundf(float(op_dict.get("turns", 2))))
		return

	if op_name == "advance_weather":
		var steps_adv: int = maxi(1, int(roundf(float(op_dict.get("steps", 1)))))
		for _s: int in range(steps_adv):
			while state.weather_queue.size() < 5:
				_refill_weather_bag()
			state.current_weather_id = state.weather_queue.pop_front() as String
			state.weather_overclock_id = ""
			state.weather_overclock_turns = 0
		return

	if op_name == "summon":
		var max_sum: int = int(roundf(float(state.gd.run_config.get("max_summons", 2))))
		while state.summons.size() >= max_sum:
			state.summons.pop_front()
		var uid: int = state.next_entity_uid
		state.next_entity_uid += 1
		state.summons.append({
			"uid": uid,
			"summon_id": str(op_dict.get("summon_id", "sentry_drone")),
			"turns": int(roundf(float(op_dict.get("turns", 3)))),
		})
		return

	if op_name == "dismantle_summon":
		if not state.summons.is_empty():
			state.summons.pop_front()
			draw_cards(int(roundf(float(op_dict.get("draw", 2)))))
			state.ep += int(roundf(float(op_dict.get("gain_ep", 1))))
		return


func rewrite_weather(weather_id: String, slot_offset: int, turns: int, from_player: bool = true) -> void:
	if from_player and state.starter_core_id == "furnace" and (weather_id == "heatwave" or weather_id == "rich_oxygen"):
		state.furnace_burn_bonus += 50
		add_overload(1000)

	if slot_offset == 0:
		if state.current_weather_id == weather_id:
			var wdef: Dictionary = state.gd.get_weather(weather_id)
			var oc_id: String = str(wdef.get("overclock_id", ""))
			if oc_id != "":
				state.weather_overclock_id = oc_id
				state.weather_overclock_turns = maxi(2, turns)
				state.stats_reactions += 1
				state.logs.append("WEATHER_OVERCLOCK %s->%s" % [weather_id, oc_id])
				state.push_visual_event({
					"type": "weather_overclock",
					"weather_id": oc_id,
				})
		else:
			if from_player and state.has_module("weather_harmonizer"):
				state.secondary_weather_id = state.current_weather_id
				state.secondary_weather_turns = 1
			state.current_weather_id = weather_id
			state.weather_overclock_id = ""
			state.weather_overclock_turns = 0
			state.logs.append("WEATHER_REWRITE %s" % weather_id)
	else:
		var idx: int = slot_offset - 1
		while state.weather_queue.size() <= idx:
			_refill_weather_bag()
		state.weather_queue[idx] = weather_id


func compute_damage(enemy: Dictionary, base_dmg: int, scope: String, elem: String, buff_pct: int, cond_pct: int, card_mult_pct: int) -> int:
	if base_dmg <= 0:
		return 0
	var dmg: int = base_dmg
	var od_out_pct: int = int(roundf(float(state.gd.run_config.get("overdrive_out_mult_pct", 200)))) if state.in_overdrive else 100

	if scope == "universal" or elem == "universal":
		dmg = int(floor(float(dmg) * float(od_out_pct) / 100.0))
		dmg = int(floor(float(dmg) * float(buff_pct) / 100.0))
		dmg = int(floor(float(dmg) * float(cond_pct) / 100.0))
		dmg = int(floor(float(dmg) * float(card_mult_pct) / 100.0))
		return maxi(0, dmg)

	# Non-universal full multiplier pipeline
	var edef: Dictionary = state.gd.get_element(elem)
	var elem_pct: int = int(roundf(float(edef.get("power_coef_pct", 100))))

	var wr_pct: int = 100
	if str(enemy.get("weak", "")) == elem:
		wr_pct = int(roundf(float(state.gd.elements_config.get("weak_mult_pct", 150))))
	elif str(enemy.get("resist", "")) == elem:
		wr_pct = int(roundf(float(state.gd.elements_config.get("resist_mult_pct", 50))))

	var w: Dictionary = state.get_effective_weather_dict()
	var w_mults: Dictionary = w.get("element_mult_pct", {}) as Dictionary
	var weather_pct: int = int(roundf(float(w_mults.get(elem, 100))))

	var crit_pct: int = 100
	if state.is_critical():
		crit_pct += int(roundf(float(state.gd.run_config.get("critical_elem_bonus_pct", 35))))

	# Gravity well bonus
	var well_pct: int = 100
	if elem == "gravity" and GridSystem.is_enemy_in_well(state, enemy):
		var te: Dictionary = state.tile_effects[int(enemy.get("tile", 0))]
		well_pct = maxi(150, int(te.get("gravity_dmg_mult_pct", 150)))

	dmg = int(floor(float(dmg) * float(elem_pct) / 100.0))
	dmg = int(floor(float(dmg) * float(wr_pct) / 100.0))
	dmg = int(floor(float(dmg) * float(weather_pct) / 100.0))
	dmg = int(floor(float(dmg) * float(crit_pct) / 100.0))
	dmg = int(floor(float(dmg) * float(well_pct) / 100.0))
	dmg = int(floor(float(dmg) * float(od_out_pct) / 100.0))
	dmg = int(floor(float(dmg) * float(buff_pct) / 100.0))
	dmg = int(floor(float(dmg) * float(cond_pct) / 100.0))
	dmg = int(floor(float(dmg) * float(card_mult_pct) / 100.0))
	return maxi(0, dmg)


func deal_calculated_damage_to_enemy(uid: int, dmg: int, pierce_pct: int, sunder: int, ignore_shield: bool, elem: String) -> void:
	var e: Dictionary = state.get_enemy_by_uid(uid)
	if e.is_empty() or not bool(e.get("alive", false)) or dmg <= 0:
		return

	var final_dmg: int = dmg
	# Tidal lock module
	if state.has_module("tidal_lock"):
		if state.last_target_uid == uid:
			state.tidal_lock_stacks = mini(3, state.tidal_lock_stacks + 1)
		else:
			state.last_target_uid = uid
			state.tidal_lock_stacks = 0
		if state.tidal_lock_stacks > 0:
			final_dmg = int(floor(float(final_dmg * (100 + state.tidal_lock_stacks * 20)) / 100.0))

	# White hot module
	var sts: Dictionary = e.get("statuses", {}) as Dictionary
	if state.has_module("white_hot") and sts.has("burn"):
		final_dmg = int(floor(float(final_dmg * 125) / 100.0))

	# Collapse stacks (from singularity core, +20% per stack, max 4)
	if sts.has("collapse") and (elem == "gravity" or ignore_shield):
		var col_data: Dictionary = sts["collapse"] as Dictionary
		var stacks: int = mini(4, int(col_data.get("value", 0)))
		if stacks > 0:
			final_dmg = int(floor(float(final_dmg * (100 + stacks * 20)) / 100.0))
			sts.erase("collapse")
			e["statuses"] = sts

	# Bidirectional emp_field vulnerability (+20% damage taken while standing in emp_field)
	if GridSystem.is_enemy_in_tile_kind(state, e, "emp_field"):
		var emp_v: int = int(roundf(float(state.gd.get_tile("emp_field").get("vuln_pct", 20))))
		final_dmg = int(floor(float(final_dmg * (100 + emp_v)) / 100.0))

	var sh_before: int = int(e.get("shield", 0))
	var hp_dmg: int = _subtract_enemy_shield(e, final_dmg, pierce_pct, sunder, ignore_shield)
	var absorbed: int = maxi(0, sh_before - int(e.get("shield", 0)))
	var sh_broken: bool = (sh_before > 0 and int(e.get("shield", 0)) == 0)
	e["hp"] = maxi(0, int(e.get("hp", 0)) - hp_dmg)
	state.push_visual_event({
		"type": "damage",
		"kind": "enemy",
		"uid": uid,
		"tile": int(e.get("tile", 0)),
		"amount": hp_dmg,
		"shield_absorbed": absorbed,
		"shield_broken": sh_broken,
		"element": elem,
		"weak": str(e.get("weak", "")) == elem,
		"ignore_shield": ignore_shield,
		"reason": "card",
	})

	# Orbit splash module (kinetic damage splashes 40% to ±1)
	if elem == "kinetic" and state.has_module("orbit_splash"):
		var splash_dmg: int = int(floor(float(final_dmg * 40) / 100.0))
		for other: Dictionary in state.get_alive_enemies():
			if int(other.get("uid", -1)) == uid:
				continue
			if GridSystem.enemy_pair_distance(state, e, other) <= 1:
				deal_direct_damage_to_enemy(int(other.get("uid", -1)), splash_dmg, false, "orbit_splash")

	if int(e.get("hp", 0)) <= 0:
		_kill_enemy(e)
	else:
		# Phase hunter on_hit_teleport
		var edef: Dictionary = state.gd.get_enemy(str(e.get("enemy_id", "")))
		if bool(edef.get("on_hit_teleport", false)) and not GridSystem.is_enemy_rooted(state, e):
			var dest: int = GridSystem.find_open_tile_far_from_player(state, 2, int(e.get("size_tiles", 1)), uid)
			if dest >= 0:
				e["tile"] = dest
				state.logs.append("BOSS_TELEPORT %s->%d" % [str(e.get("enemy_id", "")), dest])


func deal_direct_damage_to_enemy(uid: int, dmg: int, ignore_shield: bool, _reason: String) -> void:
	var e: Dictionary = state.get_enemy_by_uid(uid)
	if e.is_empty() or not bool(e.get("alive", false)) or dmg <= 0:
		return
	var final_dmg: int = dmg
	var sts: Dictionary = e.get("statuses", {}) as Dictionary
	if state.has_module("white_hot") and sts.has("burn"):
		final_dmg = int(floor(float(final_dmg * 125) / 100.0))
	if sts.has("collapse") and ignore_shield:
		var col_data: Dictionary = sts["collapse"] as Dictionary
		var stacks: int = mini(4, int(col_data.get("value", 0)))
		if stacks > 0:
			final_dmg = int(floor(float(final_dmg * (100 + stacks * 20)) / 100.0))
			sts.erase("collapse")
			e["statuses"] = sts

	if GridSystem.is_enemy_in_tile_kind(state, e, "emp_field"):
		var emp_v2: int = int(roundf(float(state.gd.get_tile("emp_field").get("vuln_pct", 20))))
		final_dmg = int(floor(float(final_dmg * (100 + emp_v2)) / 100.0))

	var sh_before: int = int(e.get("shield", 0))
	var hp_dmg: int = _subtract_enemy_shield(e, final_dmg, 0, 0, ignore_shield)
	var absorbed: int = maxi(0, sh_before - int(e.get("shield", 0)))
	var sh_broken: bool = (sh_before > 0 and int(e.get("shield", 0)) == 0)
	e["hp"] = maxi(0, int(e.get("hp", 0)) - hp_dmg)
	state.push_visual_event({
		"type": "damage",
		"kind": "enemy",
		"uid": uid,
		"tile": int(e.get("tile", 0)),
		"amount": hp_dmg,
		"shield_absorbed": absorbed,
		"shield_broken": sh_broken,
		"element": "direct",
		"weak": false,
		"ignore_shield": ignore_shield,
		"reason": _reason,
	})
	if int(e.get("hp", 0)) <= 0:
		_kill_enemy(e)


func _subtract_enemy_shield(e: Dictionary, dmg: int, pierce_pct: int, sunder: int, ignore_shield: bool) -> int:
	if ignore_shield:
		return dmg
	var sh: int = int(e.get("shield", 0))
	if sh <= 0:
		return dmg
	var eff_sh: int = maxi(0, sh - sunder)
	if pierce_pct > 0:
		eff_sh = int(floor(float(eff_sh * (100 - pierce_pct)) / 100.0))
	var absorbed: int = mini(eff_sh, dmg)
	e["shield"] = maxi(0, sh - absorbed)
	return dmg - absorbed


func _kill_enemy(e: Dictionary) -> void:
	if not bool(e.get("alive", false)):
		return
	e["alive"] = false
	e["hp"] = 0
	var dtile: int = int(e.get("tile", 0))
	var sts: Dictionary = e.get("statuses", {}) as Dictionary
	state.logs.append("ENEMY_DEAD %s@%d" % [str(e.get("enemy_id", "")), dtile])
	state.push_visual_event({
		"type": "enemy_dead",
		"uid": int(e.get("uid", -1)),
		"tile": dtile,
		"name": str(e.get("name", "")),
	})

	# Module: burn_spread_on_death
	if state.has_module("burn_spread_on_death") and sts.has("burn"):
		var bd: Dictionary = sts["burn"] as Dictionary
		GridSystem.place_tile(state, dtile, "fire", 2, self, false)
		for other: Dictionary in state.get_alive_enemies():
			if GridSystem.enemy_pair_distance(state, e, other) <= 2:
				_apply_burn(other, int(bd.get("value", 250)), int(bd.get("turns", 2)))

	# Module: grav_death_boom
	if state.has_module("grav_death_boom") and (GridSystem.is_enemy_in_well(state, e) or sts.has("collapse")):
		for other: Dictionary in state.get_alive_enemies():
			deal_direct_damage_to_enemy(int(other.get("uid", -1)), 600, false, "grav_death_boom")


func apply_collision_damage(kind: String, uid: int, mult_pct: int, source_card: CardInstance = null) -> void:
	state.stats_collisions += 1
	var base_c: int = int(roundf(float(state.gd.tile_config.get("collision_base_dmg", 400))))
	if state.starter_core_id == "catapult":
		base_c += 200
	var total_dmg: int = int(floor(float(base_c) * float(state.phase_collision_mult_pct) / 100.0))
	total_dmg = int(floor(float(total_dmg) * float(mult_pct) / 100.0))
	if state.in_overdrive:
		total_dmg = int(floor(float(total_dmg * int(roundf(float(state.gd.run_config.get("overdrive_out_mult_pct", 200))))) / 100.0))

	if kind == "enemy":
		var e_col: Dictionary = state.get_enemy_by_uid(uid)
		var c_tile: int = int(e_col.get("tile", 0)) if not e_col.is_empty() else 0
		state.push_visual_event({
			"type": "collision",
			"kind": "enemy",
			"uid": uid,
			"tile": c_tile,
			"amount": total_dmg,
		})
		deal_direct_damage_to_enemy(uid, total_dmg, false, "collision")
		var w: Dictionary = state.get_effective_weather_dict()
		var sp_pct: int = int(roundf(float(w.get("collision_splash_pct", 0))))
		if sp_pct > 0:
			var e_src: Dictionary = state.get_enemy_by_uid(uid)
			if not e_src.is_empty():
				var sp_dmg: int = int(floor(float(total_dmg * sp_pct) / 100.0))
				for other: Dictionary in state.get_alive_enemies():
					if int(other.get("uid", -1)) != uid and GridSystem.enemy_pair_distance(state, e_src, other) <= 1:
						deal_direct_damage_to_enemy(int(other.get("uid", -1)), sp_dmg, false, "gale_splash")
	elif kind == "obstacle":
		var o: Dictionary = state.get_obstacle_by_uid(uid)
		if not o.is_empty() and bool(o.get("alive", false)):
			state.push_visual_event({
				"type": "collision",
				"kind": "obstacle",
				"uid": uid,
				"tile": int(o.get("tile", 0)),
				"amount": total_dmg,
			})
			o["hp"] = int(o.get("hp", 0)) - total_dmg
			if int(o.get("hp", 0)) <= 0:
				_destroy_obstacle(o)
	elif kind == "player":
		state.push_visual_event({
			"type": "collision",
			"kind": "player",
			"uid": 0,
			"tile": state.player_tile,
			"amount": total_dmg,
		})
		_apply_self_damage(total_dmg, false)

	# Catapult passive: first collision per turn gives +1 EP + draw 1
	if state.starter_core_id == "catapult" and not state.catapult_triggered_this_turn:
		state.catapult_triggered_this_turn = true
		state.ep += 1
		draw_cards(1)

	# Module: collision_refund (up to 2/turn)
	if state.has_module("collision_refund") and state.collision_refund_used < 2:
		state.collision_refund_used += 1
		state.ep += 1

	# Mutation: kinetic_refund (up to 2/turn)
	if source_card != null and source_card.has_mutation("kinetic_refund") and state.kinetic_refund_used < 2:
		state.kinetic_refund_used += 1
		state.ep += 1


func _destroy_obstacle(o: Dictionary) -> void:
	o["alive"] = false
	var otile: int = int(o.get("tile", 0))
	var odef: Dictionary = state.gd.get_obstacle(str(o.get("obstacle_id", "")))
	var exp_dmg: int = int(roundf(float(odef.get("explode_on_break_dmg", 0))))
	if exp_dmg > 0:
		var erange: int = int(roundf(float(odef.get("explode_range", 1))))
		var etile_id: String = str(odef.get("explode_tile", ""))
		state.logs.append("OBSTACLE_EXPLODE %s@%d" % [str(o.get("obstacle_id", "")), otile])
		state.push_visual_event({
			"type": "barrel_explode",
			"tile": otile,
		})
		var hit_uids: Dictionary[int, bool] = {}
		for t: int in GridSystem.tiles_in_radius(state, otile, erange):
			var occ: Dictionary = state.get_entity_at_tile(t)
			if str(occ.get("kind", "")) == "enemy":
				var ex_uid: int = int(occ.get("uid", -1))
				if not hit_uids.has(ex_uid):
					hit_uids[ex_uid] = true
					deal_direct_damage_to_enemy(ex_uid, exp_dmg, false, "barrel_explode")
			elif str(occ.get("kind", "")) == "player":
				_apply_self_damage(exp_dmg, false)
			if etile_id != "":
				GridSystem.place_tile(state, t, etile_id, 2, self, false)


func trigger_deflagration(center_tile: int, oxy_tier: int) -> void:
	var rdef: Dictionary = state.gd.get_reaction("deflagration")
	var dmg: int = int(roundf(float(rdef.get("dmg", 1000))))
	var splash: int = int(roundf(float(rdef.get("splash_dmg", 500))))
	var mult_pct: int = 100
	if oxy_tier >= 2:
		mult_pct = int(floor(float(mult_pct * 150) / 100.0))
	var w: Dictionary = state.get_effective_weather_dict()
	var w_dm: int = int(roundf(float(w.get("deflagration_mult_pct", 100))))
	if w_dm > 100:
		mult_pct = int(floor(float(mult_pct * w_dm) / 100.0))
	if state.is_critical():
		var crit_r: int = int(roundf(float(state.gd.run_config.get("critical_reaction_bonus_pct", 50))))
		mult_pct = int(floor(float(mult_pct * (100 + crit_r)) / 100.0))
	if state.has_module("oxy_amplifier"):
		mult_pct = int(floor(float(mult_pct * 150) / 100.0))
		add_overload(-1000)
	if state.in_overdrive:
		mult_pct = int(floor(float(mult_pct * int(roundf(float(state.gd.run_config.get("overdrive_out_mult_pct", 200))))) / 100.0))

	var center_dmg: int = int(floor(float(dmg * mult_pct) / 100.0))
	var splash_dmg: int = int(floor(float(splash * mult_pct) / 100.0))
	state.push_visual_event({
		"type": "reaction",
		"id": "deflagration",
		"tile": center_tile,
	})
	# Centre first, then the 4 orthogonal neighbours; a multi-tile enemy is hit once.
	var blast_tiles: Array[int] = [center_tile]
	blast_tiles.append_array(GridSystem.neighbors4(state, center_tile))
	var hit_uids: Dictionary[int, bool] = {}
	for t: int in blast_tiles:
		if not GridSystem.is_valid_tile(state, t):
			continue
		var d: int = center_dmg if t == center_tile else splash_dmg
		var occ: Dictionary = state.get_entity_at_tile(t)
		if str(occ.get("kind", "")) == "enemy":
			var df_uid: int = int(occ.get("uid", -1))
			if hit_uids.has(df_uid):
				continue
			hit_uids[df_uid] = true
			deal_direct_damage_to_enemy(df_uid, d, true, "deflagration")
		elif str(occ.get("kind", "")) == "obstacle":
			var o: Dictionary = state.get_obstacle_by_uid(int(occ.get("uid", -1)))
			if not o.is_empty():
				o["hp"] = int(o.get("hp", 0)) - d
				if int(o.get("hp", 0)) <= 0:
					_destroy_obstacle(o)


func gain_player_shield(amount: int) -> void:
	if amount <= 0 or state.shield_blocked_until_turn_start:
		return
	var w: Dictionary = state.get_effective_weather_dict()
	var sh_pct: int = int(roundf(float(w.get("shield_gain_pct", 100))))
	var gained: int = int(floor(float(amount * sh_pct) / 100.0))
	state.player_shield += gained
	var cap: int = int(roundf(float(state.gd.run_config.get("shield_cap", 0))))
	if cap > 0 and state.player_shield > cap:
		state.player_shield = cap
	state.push_visual_event({
		"type": "shield",
		"tile": state.player_tile,
		"amount": gained,
	})


func add_overload(amount: int) -> void:
	var ov_max: int = int(roundf(float(state.gd.run_config.get("overload_max", 10000))))
	state.overload = maxi(0, state.overload + amount)
	if state.overload >= ov_max and not state.in_overdrive:
		state.overload = ov_max
		if state.phase == "player":
			_trigger_overdrive()
		else:
			state.pending_overdrive = true


func _trigger_overdrive() -> void:
	var cfg: Dictionary = state.gd.run_config
	state.in_overdrive = true
	state.stats_overdrives += 1
	state.player_shield = 0
	state.shield_blocked_until_turn_start = true
	state.logs.append("OVERDRIVE_TRIGGERED T%d" % state.turn)
	state.push_visual_event({
		"type": "overdrive",
		"tile": state.player_tile,
	})

	var sw_dmg: int = int(roundf(float(cfg.get("overdrive_shockwave_dmg", 400))))
	var sw_range: int = int(roundf(float(cfg.get("overdrive_shockwave_range", 2))))
	var sw_push: int = int(roundf(float(cfg.get("overdrive_shockwave_push", 1))))
	var place_fire: bool = false
	if state.has_module("overdrive_reactor"):
		sw_dmg = int(floor(float(sw_dmg * 250) / 100.0))
		place_fire = true

	var hit_enemies: Array[Dictionary] = []
	for e: Dictionary in state.get_alive_enemies():
		if GridSystem.enemy_distance_to_tile(state, e, state.player_tile) <= sw_range:
			hit_enemies.append(e)
	# Push far to near (Manhattan distance from the player)
	_sort_enemies_by_player_distance(hit_enemies, true)
	for e: Dictionary in hit_enemies:
		var euid: int = int(e.get("uid", -1))
		var sw_dir: Vector2i = GridSystem.direction_away(state, state.player_tile, GridSystem.enemy_closest_tile(state, e, state.player_tile))
		deal_direct_damage_to_enemy(euid, sw_dmg, true, "overdrive_shockwave")
		if bool(e.get("alive", false)):
			GridSystem.displace_unit_dir(state, "enemy", euid, sw_dir, sw_push, self)
		if place_fire:
			GridSystem.place_tile(state, int(e.get("tile", 0)), "fire", 2, self, false)

	draw_cards(int(roundf(float(cfg.get("overdrive_draw", 2)))))


func end_turn(discard_instance_ids: Array[int] = []) -> Dictionary:
	if state.result != "ongoing" or state.phase != "player":
		return { "ok": false, "reason": "not_player_phase" }
	var max_disc: int = int(roundf(float(state.gd.run_config.get("max_manual_discard", 2))))
	if discard_instance_ids.size() > max_disc:
		return { "ok": false, "reason": "too_many_discards" }

	# Validate unique IDs all in hand
	var seen_d: Dictionary[int, bool] = {}
	var to_discard: Array[CardInstance] = []
	for id_val: int in discard_instance_ids:
		if seen_d.has(id_val):
			return { "ok": false, "reason": "duplicate_discard_id" }
		var ci: CardInstance = state.get_card_in_hand(id_val)
		if ci == null:
			return { "ok": false, "reason": "discard_not_in_hand" }
		seen_d[id_val] = true
		to_discard.append(ci)

	# 3. Manual discard (triggers vent_discard mutation)
	for ci: CardInstance in to_discard:
		state.hand.erase(ci)
		ci.retain_turns = 0
		ci.temp_cost_delta = 0
		state.discard_pile.append(ci)
		if ci.has_mutation("vent_discard"):
			add_overload(-1500)
			gain_player_shield(400)
			state.logs.append("MUTATION vent_discard %s" % ci.card_id)

	# Retain remaining cards
	for ci: CardInstance in state.hand:
		ci.retain_turns = mini(3, ci.retain_turns + 1)

	# Store remaining EP in capacitor if armed
	if state.capacitor_turns > 0 and state.ep > 0:
		state.capacitor_stored_ep += state.ep
		state.ep = 0

	# 4. Enemy turn
	state.phase = "enemy"
	_execute_enemy_turn()
	_check_battle_end()
	if state.result != "ongoing":
		return { "ok": true, "result": state.result }

	# 5. End-of-turn settlement
	_settle_end_of_turn()
	state.push_visual_event({
		"type": "eot_settlement",
		"player_hp": state.player_hp,
		"player_shield": state.player_shield,
		"player_tile": state.player_tile,
	})
	_check_battle_end(true)
	if state.result != "ongoing":
		return { "ok": true, "result": state.result }

	state.turn += 1
	start_turn()
	state.push_visual_event({
		"type": "turn_start",
		"turn": state.turn,
		"weather_id": state.current_weather_id,
		"player_hp": state.player_hp,
		"player_shield": state.player_shield,
		"player_tile": state.player_tile,
	})
	return { "ok": true, "result": state.result }


func _make_enemy_step_snapshot(e: Dictionary) -> Dictionary:
	return {
		"player_hp": state.player_hp,
		"player_shield": state.player_shield,
		"player_tile": state.player_tile,
		"enemy_hp": int(e.get("hp", 0)),
		"enemy_shield": int(e.get("shield", 0)),
		"enemy_tile": int(e.get("tile", 0)),
		"enemy_alive": bool(e.get("alive", false)),
	}


func _execute_enemy_turn() -> void:
	var alive_sorted: Array[Dictionary] = state.get_alive_enemies()
	alive_sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("tile", 0)) < int(b.get("tile", 0)))
	var od_in_pct: int = int(roundf(float(state.gd.run_config.get("overdrive_in_mult_pct", 200)))) if state.in_overdrive else 100

	for e: Dictionary in alive_sorted:
		if not bool(e.get("alive", false)) or state.player_hp <= 0:
			continue
		var euid: int = int(e.get("uid", -1))
		var eid: String = str(e.get("enemy_id", ""))
		var ename: String = str(e.get("name", eid))
		var edef: Dictionary = state.gd.get_enemy(eid)
		var actions: Array = edef.get("actions", []) as Array
		if actions.is_empty():
			continue
		var aidx: int = int(e.get("action_index", 0)) % actions.size()
		var act: Dictionary = actions[aidx] as Dictionary
		state.stats_enemy_actions += 1
		var from_tile: int = int(e.get("tile", 0))

		# Committed 2D melee pursuit (planned at turn start when out of range): advance & gain shield,
		# keeping action_index ready so the enemy immediately threatens melee strike next turn.
		if bool(e.get("planned_pursuit", false)):
			var p_steps: int = int(e.get("planned_pursuit_steps", GridSystem.get_enemy_pursuit_steps(state, e, act)))
			var p_shield: int = int(e.get("planned_pursuit_shield", GridSystem.get_enemy_pursuit_shield(state, e, act)))
			e["planned_pursuit"] = false
			e["planned_pursuit_dest"] = -1
			state.stats_pursuits += 1
			var p_start_ev: Dictionary = {
				"type": "enemy_action_start",
				"uid": euid,
				"enemy_id": eid,
				"enemy_name": ename,
				"action_name": "前压追击",
				"from_tile": from_tile,
				"intent_tiles": [] as Array[int],
				"dmg": 0,
				"is_pursuit": true,
				"action_kind": "pursuit",
			}
			p_start_ev.merge(_make_enemy_step_snapshot(e), true)
			state.push_visual_event(p_start_ev)

			var moved_p: int = GridSystem.execute_pursuit_move(state, e, p_steps, self)
			var after_tile: int = int(e.get("tile", from_tile))
			if moved_p > 0 and after_tile != from_tile:
				state.logs.append("ENEMY_PURSUIT %s %d->%d" % [eid, from_tile, after_tile])
				var pmv_ev: Dictionary = {
					"type": "enemy_move",
					"uid": euid,
					"from_tile": from_tile,
					"to_tile": after_tile,
				}
				pmv_ev.merge(_make_enemy_step_snapshot(e), true)
				state.push_visual_event(pmv_ev)
			if p_shield > 0 and bool(e.get("alive", false)):
				e["shield"] = int(e.get("shield", 0)) + p_shield
				var psh_ev: Dictionary = {
					"type": "enemy_shield",
					"uid": euid,
					"tile": int(e.get("tile", after_tile)),
					"amount": p_shield,
				}
				psh_ev.merge(_make_enemy_step_snapshot(e), true)
				state.push_visual_event(psh_ev)

			var p_end_ev: Dictionary = {
				"type": "enemy_action_end",
				"uid": euid,
			}
			p_end_ev.merge(_make_enemy_step_snapshot(e), true)
			state.push_visual_event(p_end_ev)
			continue

		e["action_index"] = aidx + 1
		var act_name: String = str(act.get("name", "行动"))
		var intent_tiles: Array[int] = GridSystem.compute_enemy_intent_tiles(state, e, act)
		var dmg: int = int(roundf(float(act.get("damage", 0))))
		if dmg > 0:
			dmg = int(floor(float(dmg * state.enemy_dmg_mult_pct) / 100.0))
		var sts: Dictionary = e.get("statuses", {}) as Dictionary
		if sts.has("weaken"):
			dmg = int(floor(float(dmg * 70) / 100.0))

		var action_kind: String = "skill"
		if dmg > 0:
			action_kind = "attack"
		elif int(roundf(float(act.get("self_shield", 0)))) > 0:
			action_kind = "shield"

		var start_ev: Dictionary = {
			"type": "enemy_action_start",
			"uid": euid,
			"enemy_id": eid,
			"enemy_name": ename,
			"action_name": act_name,
			"from_tile": from_tile,
			"intent_tiles": intent_tiles.duplicate(),
			"dmg": dmg,
			"is_pursuit": false,
			"action_kind": action_kind,
		}
		start_ev.merge(_make_enemy_step_snapshot(e), true)
		state.push_visual_event(start_ev)

		var ff: bool = bool(act.get("friendly_fire", false))
		if dmg > 0:
			var in_box: bool = intent_tiles.has(state.player_tile)
			var evaded_by_dodge: bool = false
			var hit_player: bool = false
			var dodged: bool = false
			if in_box:
				state.stats_red_box_hit += 1
				var dodge_before: int = state.player_dodge
				var hit_dmg: int = int(floor(float(dmg * od_in_pct) / 100.0))
				if state.player_statuses.has("emp_vuln"):
					var ev_pct: int = int((state.player_statuses["emp_vuln"] as Dictionary).get("value", 20))
					hit_dmg = int(floor(float(hit_dmg * (100 + ev_pct)) / 100.0))
				_apply_enemy_attack_to_player(hit_dmg)
				evaded_by_dodge = (dodge_before > 0 and state.player_dodge < dodge_before)
				hit_player = not evaded_by_dodge
				dodged = evaded_by_dodge
			elif str(act.get("range_pattern", "self")) != "self":
				state.stats_red_box_dodged += 1
				dodged = true

			var atk_ev: Dictionary = {
				"type": "enemy_attack",
				"uid": euid,
				"from_tile": from_tile,
				"tiles": intent_tiles.duplicate(),
				"dmg": dmg,
				"hit_player": hit_player,
				"dodged": dodged,
				"evaded_by_dodge": evaded_by_dodge,
			}
			atk_ev.merge(_make_enemy_step_snapshot(e), true)
			state.push_visual_event(atk_ev)

			if ff:
				var hit_other_uids: Dictionary[int, bool] = {}
				for t: int in intent_tiles:
					var occ: Dictionary = state.get_entity_at_tile(t)
					if str(occ.get("kind", "")) == "enemy":
						var ouid: int = int(occ.get("uid", -1))
						if ouid != euid and not hit_other_uids.has(ouid):
							hit_other_uids[ouid] = true
							state.logs.append("FRIENDLY_FIRE %s->%d" % [eid, ouid])
							deal_direct_damage_to_enemy(ouid, dmg, false, "friendly_fire")
					elif str(occ.get("kind", "")) == "obstacle":
						var o_uid: int = int(occ.get("uid", -1))
						var ob: Dictionary = state.get_obstacle_by_uid(o_uid)
						if not ob.is_empty():
							ob["hp"] = int(ob.get("hp", 0)) - dmg
							if int(ob.get("hp", 0)) <= 0:
								_destroy_obstacle(ob)

		if act.has("self_shield"):
			var sh_gain: int = int(roundf(float(act.get("self_shield", 0))))
			e["shield"] = int(e.get("shield", 0)) + sh_gain
			if sh_gain > 0:
				var sh_ev: Dictionary = {
					"type": "enemy_shield",
					"uid": euid,
					"tile": int(e.get("tile", from_tile)),
					"amount": sh_gain,
				}
				sh_ev.merge(_make_enemy_step_snapshot(e), true)
				state.push_visual_event(sh_ev)
		if act.has("move_toward_player"):
			var mv_pre: int = int(e.get("tile", from_tile))
			var mv_from: int = GridSystem.enemy_closest_tile(state, e, state.player_tile)
			var mv_dir: Vector2i = GridSystem.direction_toward(state, mv_from, state.player_tile)
			GridSystem.displace_unit_dir(state, "enemy", euid, mv_dir, int(roundf(float(act.get("move_toward_player", 1)))), self)
			var mv_post: int = int(e.get("tile", mv_pre))
			if mv_post != mv_pre:
				var mv_ev: Dictionary = {
					"type": "enemy_move",
					"uid": euid,
					"from_tile": mv_pre,
					"to_tile": mv_post,
				}
				mv_ev.merge(_make_enemy_step_snapshot(e), true)
				state.push_visual_event(mv_ev)
		if act.has("push_player") and intent_tiles.has(state.player_tile):
			# Negative = knock the player away from the attacker, positive = yank toward it.
			var pp: int = int(roundf(float(act.get("push_player", -1))))
			var pp_from: int = GridSystem.enemy_closest_tile(state, e, state.player_tile)
			var pp_dir: Vector2i = GridSystem.direction_away(state, pp_from, state.player_tile)
			if pp > 0:
				pp_dir = -pp_dir
			GridSystem.displace_unit_dir(state, "player", 0, pp_dir, absi(pp), self)
		if act.has("rewrite_weather"):
			rewrite_weather(str(act.get("rewrite_weather", "")), 0, 2, false)
		if act.has("place_tile"):
			var pt_target_mode: String = str(act.get("place_tile_target", ""))
			var pt_tile: int = int(e.get("tile", 0))
			if pt_target_mode == "player":
				pt_tile = state.player_tile
			elif pt_target_mode == "target":
				if intent_tiles.has(state.player_tile):
					pt_tile = state.player_tile
				elif not intent_tiles.is_empty():
					var best_pt: int = intent_tiles[0]
					var best_pd: int = 999
					for cand_t: int in intent_tiles:
						var cd: int = GridSystem.manhattan(state, cand_t, state.player_tile)
						if cd < best_pd:
							best_pd = cd
							best_pt = cand_t
					pt_tile = best_pt
				else:
					pt_tile = state.player_tile
			elif pt_target_mode == "" and str(act.get("range_pattern", "")) == "player_and_adj":
				pt_tile = state.player_tile
			var pt_id: String = str(act.get("place_tile", ""))
			var pt_turns: int = int(roundf(float(act.get("place_tile_turns", 2))))
			GridSystem.place_tile(state, pt_tile, pt_id, pt_turns, self, false)
			var tp_ev: Dictionary = {
				"type": "tile_placed",
				"uid": euid,
				"tile": pt_tile,
				"tile_id": pt_id,
				"turns": pt_turns,
			}
			tp_ev.merge(_make_enemy_step_snapshot(e), true)
			state.push_visual_event(tp_ev)
		if act.has("mark_player_tiles"):
			var marked: Array[int] = [state.player_tile]
			marked.append_array(GridSystem.neighbors4(state, state.player_tile))
			marked.sort()
			e["locked_tiles"] = marked
		if act.has("lock_element_turns"):
			state.element_lock_turns = maxi(state.element_lock_turns, int(roundf(float(act.get("lock_element_turns", 2)))))
		if act.has("add_player_overload"):
			add_overload(int(roundf(float(act.get("add_player_overload", 0)))))
		if bool(act.get("teleport_away", false)) and not GridSystem.is_enemy_rooted(state, e):
			var tp_pre: int = int(e.get("tile", from_tile))
			var dest: int = GridSystem.find_open_tile_far_from_player(state, 2, int(e.get("size_tiles", 1)), euid)
			if dest >= 0 and dest != tp_pre:
				e["tile"] = dest
				var tp_mv: Dictionary = {
					"type": "enemy_move",
					"uid": euid,
					"from_tile": tp_pre,
					"to_tile": dest,
				}
				tp_mv.merge(_make_enemy_step_snapshot(e), true)
				state.push_visual_event(tp_mv)

		var end_ev: Dictionary = {
			"type": "enemy_action_end",
			"uid": euid,
		}
		end_ev.merge(_make_enemy_step_snapshot(e), true)
		state.push_visual_event(end_ev)


func _settle_end_of_turn() -> void:
	# Enemy burn DoT and status decay
	for e: Dictionary in state.get_alive_enemies():
		var sts: Dictionary = e.get("statuses", {}) as Dictionary
		if sts.has("burn"):
			var bd: Dictionary = sts["burn"] as Dictionary
			var b_dmg: int = int(bd.get("value", 0))
			deal_direct_damage_to_enemy(int(e.get("uid", -1)), b_dmg, true, "burn_dot")
		_decay_status_dict(sts)
		e["statuses"] = sts

	# Weather end-of-turn hazard
	var w: Dictionary = state.get_effective_weather_dict()
	var hazard: int = int(roundf(float(w.get("end_turn_hazard_dmg", 0))))
	if hazard > 0:
		for e: Dictionary in state.get_alive_enemies():
			deal_direct_damage_to_enemy(int(e.get("uid", -1)), hazard, true, "weather_hazard")
		_apply_hazard_to_player(hazard)
	var end_ov: int = int(roundf(float(w.get("end_turn_overload", 0))))
	if end_ov > 0:
		add_overload(end_ov)

	# Overheat residue in hand triggers self-damage
	for ci: CardInstance in state.hand:
		if ci.card_id == "overheat_residue":
			var res_dmg: int = 400
			if state.has_module("overdrive_reactor"):
				res_dmg = 200
			_apply_self_damage(res_dmg, true)

	# End overdrive: reset overload and shuffle 1 overheat_residue into discard
	if state.in_overdrive:
		state.in_overdrive = false
		state.overload = 0
		_create_card_instance("overheat_residue", [], state.discard_pile)
		state.logs.append("OVERDRIVE_ENDED +residue")

	# Decay player statuses, element lock, tiles, obstacles, summons
	_decay_status_dict(state.player_statuses)
	if state.element_lock_turns > 0:
		state.element_lock_turns -= 1

	for t: int in range(state.grid_size):
		var te: Dictionary = state.tile_effects[t]
		if not te.is_empty():
			te["turns"] = int(te.get("turns", 1)) - 1
			if int(te.get("turns", 0)) <= 0:
				state.tile_effects[t] = {}

	for o: Dictionary in state.obstacles:
		if bool(o.get("alive", false)):
			o["turns"] = int(o.get("turns", 1)) - 1
			if int(o.get("turns", 0)) <= 0:
				o["alive"] = false

	var kept_summons: Array[Dictionary] = []
	for s: Dictionary in state.summons:
		s["turns"] = int(s.get("turns", 1)) - 1
		if int(s.get("turns", 0)) > 0:
			kept_summons.append(s)
	state.summons = kept_summons


func _apply_enemy_attack_to_player(dmg: int) -> void:
	if dmg <= 0:
		return
	if state.player_dodge > 0:
		state.player_dodge -= 1
		state.logs.append("PLAYER_DODGED %d" % dmg)
		state.push_visual_event({
			"type": "dodge",
			"tile": state.player_tile,
			"avoided": dmg,
		})
		return
	var sh_before: int = state.player_shield
	var absorbed: int = mini(state.player_shield, dmg)
	state.player_shield -= absorbed
	var sh_broken: bool = (sh_before > 0 and state.player_shield == 0)
	var hp_loss: int = dmg - absorbed
	state.player_hp = maxi(0, state.player_hp - hp_loss)
	state.push_visual_event({
		"type": "damage",
		"kind": "player",
		"uid": 0,
		"tile": state.player_tile,
		"amount": hp_loss,
		"shield_absorbed": absorbed,
		"shield_broken": sh_broken,
		"element": "enemy",
		"weak": false,
		"ignore_shield": false,
		"reason": "enemy_attack",
	})


func _apply_hazard_to_player(dmg: int) -> void:
	var h: int = dmg
	if state.has_module("thermal_shield_vent"):
		h = int(floor(float(h) / 2.0))
		gain_player_shield(300)
	if state.in_overdrive:
		h = int(floor(float(h * int(roundf(float(state.gd.run_config.get("overdrive_in_mult_pct", 200))))) / 100.0))
	state.player_hp = maxi(0, state.player_hp - h)
	state.push_visual_event({
		"type": "damage",
		"kind": "player",
		"uid": 0,
		"tile": state.player_tile,
		"amount": h,
		"shield_absorbed": 0,
		"element": "thermal",
		"weak": false,
		"ignore_shield": true,
		"reason": "hazard",
	})


func _apply_self_damage(dmg: int, ignore_shield: bool) -> void:
	if dmg <= 0:
		return
	var hp_loss: int = dmg
	var absorbed: int = 0
	var sh_broken: bool = false
	if not ignore_shield:
		var sh_before: int = state.player_shield
		absorbed = mini(state.player_shield, dmg)
		state.player_shield -= absorbed
		sh_broken = (sh_before > 0 and state.player_shield == 0)
		hp_loss = dmg - absorbed
	state.player_hp = maxi(0, state.player_hp - hp_loss)
	state.push_visual_event({
		"type": "damage",
		"kind": "player",
		"uid": 0,
		"tile": state.player_tile,
		"amount": hp_loss,
		"shield_absorbed": absorbed,
		"shield_broken": sh_broken,
		"element": "enemy",
		"weak": false,
		"ignore_shield": ignore_shield,
		"reason": "self_damage",
	})


func _apply_burn(enemy: Dictionary, base_val: int, base_turns: int) -> void:
	var val: int = base_val + state.furnace_burn_bonus
	var turns: int = base_turns
	var psts: Dictionary = state.player_statuses
	if psts.has("burn_mult_turn"):
		var bmt: Dictionary = psts["burn_mult_turn"] as Dictionary
		val = int(floor(float(val * (100 + int(bmt.get("value", 0)))) / 100.0))
	if psts.has("next_thermal_extra_turn"):
		var nte: Dictionary = psts["next_thermal_extra_turn"] as Dictionary
		turns += int(nte.get("value", 1))
		psts.erase("next_thermal_extra_turn")

	var sts: Dictionary = enemy.get("statuses", {}) as Dictionary
	if sts.has("burn"):
		var cur: Dictionary = sts["burn"] as Dictionary
		cur["value"] = maxi(int(cur.get("value", 0)), val)
		cur["turns"] = mini(5, int(cur.get("turns", 0)) + turns)
	else:
		sts["burn"] = { "value": val, "turns": mini(5, turns) }
	enemy["statuses"] = sts

	# Solar storm overclock splashes 200 to all enemies on ignite
	var w: Dictionary = state.get_effective_weather_dict()
	var splash: int = int(roundf(float(w.get("ignite_splash_all_dmg", 0))))
	if splash > 0:
		for other: Dictionary in state.get_alive_enemies():
			deal_direct_damage_to_enemy(int(other.get("uid", -1)), splash, false, "solar_storm_ignite")


func _add_status(sts: Dictionary, st_name: String, val: int, turns: int, additive: bool) -> void:
	if sts.has(st_name):
		var cur: Dictionary = sts[st_name] as Dictionary
		cur["value"] = int(cur.get("value", 0)) + val if additive else maxi(int(cur.get("value", 0)), val)
		cur["turns"] = maxi(int(cur.get("turns", 0)), turns)
	else:
		sts[st_name] = { "value": val, "turns": turns }


func _decay_status_dict(sts: Dictionary) -> void:
	var to_remove: Array[String] = []
	for k_var: Variant in sts.keys():
		var k: String = str(k_var)
		var d: Dictionary = sts[k_var] as Dictionary
		var t: int = int(d.get("turns", 1))
		if t >= 90:
			continue
		t -= 1
		if t <= 0:
			to_remove.append(k)
		else:
			d["turns"] = t
	for rk: String in to_remove:
		sts.erase(rk)


func _resolve_enemy_targets(target_mode: String, target_euid: int) -> Array[Dictionary]:
	if target_mode == "all_enemies":
		return state.get_alive_enemies()
	var e: Dictionary = state.get_enemy_by_uid(target_euid)
	if not e.is_empty() and bool(e.get("alive", false)):
		return [e]
	return []


func _infer_card_target_kind(cdef: Dictionary) -> String:
	for op_raw: Variant in (cdef.get("ops", []) as Array):
		var od: Dictionary = op_raw as Dictionary
		var op_n: String = str(od.get("op", ""))
		if op_n == "move_to_tile":
			return "move_tile"
		if op_n == "spawn_obstacle":
			return "empty_tile"
		if op_n == "place_tile" and str(od.get("target", "")) == "tile":
			return "tile"
		if op_n == "pull_to_center" and str(od.get("center", "target_tile")) == "target_tile":
			return "tile"
		if str(od.get("target", "")) == "enemy":
			return "enemy"
	return "enemy"


func _get_move_to_tile_max_steps(cdef: Dictionary) -> int:
	for op_raw: Variant in (cdef.get("ops", []) as Array):
		var od: Dictionary = op_raw as Dictionary
		if str(od.get("op", "")) == "move_to_tile":
			return maxi(1, int(roundf(float(od.get("max_steps", 2)))))
	return 1


# ---------------------------------------------------------------------------
# 2D displacement helpers
# ---------------------------------------------------------------------------

## Sorts enemies by Manhattan distance to the player (far first when `far_first`); ties by tile then uid.
func _sort_enemies_by_player_distance(arr: Array[Dictionary], far_first: bool) -> void:
	var ptile: int = state.player_tile
	var st_ref: BattleState = state
	arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: int = GridSystem.enemy_distance_to_tile(st_ref, a, ptile)
		var db: int = GridSystem.enemy_distance_to_tile(st_ref, b, ptile)
		if da != db:
			return da > db if far_first else da < db
		var ta: int = int(a.get("tile", 0))
		var tb: int = int(b.get("tile", 0))
		if ta != tb:
			return ta > tb if far_first else ta < tb
		return int(a.get("uid", 0)) < int(b.get("uid", 0))
	)


## move_self direction: explicit `direction` (negative delta reverses it), otherwise
## delta > 0 steps toward the nearest enemy and delta < 0 away from it.
func _resolve_move_self_dir(dir_name: String, delta: int) -> Vector2i:
	var forced: Vector2i = GridSystem.direction_from_name(dir_name)
	if forced != GridSystem.DIR_NONE:
		return forced if delta > 0 else -forced
	var alive: Array[Dictionary] = state.get_alive_enemies()
	var toward: Vector2i = GridSystem.DIR_RIGHT
	if not alive.is_empty():
		var nearest: Dictionary = _find_nearest_enemy(alive)
		var near_t: int = GridSystem.enemy_closest_tile(state, nearest, state.player_tile)
		var d: Vector2i = GridSystem.direction_toward(state, state.player_tile, near_t)
		if d != GridSystem.DIR_NONE:
			toward = d
	return toward if delta > 0 else -toward


## Tile the player would reach with a one-step move_self (delta sign picks toward/away from the
## nearest enemy); -1 when blocked by a wall or a unit. Read-only preview for bots and UI hints.
func preview_move_self_tile(delta: int, dir_name: String = "") -> int:
	if delta == 0:
		return state.player_tile
	var dir: Vector2i = _resolve_move_self_dir(dir_name, delta)
	var t: int = GridSystem.step(state, state.player_tile, dir)
	if t < 0 or not state.get_entity_at_tile(t).is_empty():
		return -1
	return t


## Pulls every alive enemy whose footprint is orthogonally adjacent to `center` toward it.
func _pull_adjacent_enemies_toward(center: int, steps: int) -> void:
	var to_pull: Array[int] = []
	for e: Dictionary in state.get_alive_enemies():
		if GridSystem.enemy_distance_to_tile(state, e, center) == 1:
			to_pull.append(int(e.get("uid", -1)))
	for euid: int in to_pull:
		var eref: Dictionary = state.get_enemy_by_uid(euid)
		if eref.is_empty() or not bool(eref.get("alive", false)):
			continue
		var from_t: int = GridSystem.enemy_closest_tile(state, eref, center)
		var dir: Vector2i = GridSystem.direction_toward(state, from_t, center)
		GridSystem.displace_unit_dir(state, "enemy", euid, dir, steps, self, 0, null, true)


## pull_to_center: drags enemies within Manhattan `radius` of a centre tile toward it, one tile at
## a time, never past the centre. A blocked step is a gather collision (both take collision damage).
func _execute_pull_to_center(op_dict: Dictionary, ctx: Dictionary, source_card: CardInstance) -> void:
	var center_mode: String = str(op_dict.get("center", "target_tile"))
	var target_euid: int = int(ctx.get("target_enemy_uid", -1))
	var center: int = -1
	if center_mode == "player":
		center = state.player_tile
	elif center_mode == "enemy_tile":
		var ce: Dictionary = state.get_enemy_by_uid(target_euid)
		if not ce.is_empty():
			center = int(ce.get("tile", -1))
	else:
		center = int(ctx.get("target_tile", -1))
	if not GridSystem.is_valid_tile(state, center):
		return
	var radius: int = maxi(0, int(roundf(float(op_dict.get("radius", 1)))))
	var max_steps: int = maxi(1, int(roundf(float(op_dict.get("steps", 1)))))
	var tgt_mode: String = str(op_dict.get("target", "all_enemies"))
	var targets: Array[Dictionary] = []
	for e: Dictionary in _resolve_enemy_targets(tgt_mode, target_euid):
		var d0: int = GridSystem.enemy_distance_to_tile(state, e, center)
		if d0 > 0 and d0 <= radius:
			targets.append(e)
	var st_ref: BattleState = state
	targets.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: int = GridSystem.enemy_distance_to_tile(st_ref, a, center)
		var db: int = GridSystem.enemy_distance_to_tile(st_ref, b, center)
		if da != db:
			return da < db
		return int(a.get("uid", 0)) < int(b.get("uid", 0))
	)
	state.push_visual_event({ "type": "reaction", "id": "gravity_gather", "tile": center })
	for e: Dictionary in targets:
		var euid: int = int(e.get("uid", -1))
		for s: int in range(max_steps):
			if not bool(e.get("alive", false)):
				break
			if GridSystem.enemy_distance_to_tile(state, e, center) <= 0:
				break
			if s > 0 and GridSystem.is_enemy_rooted(state, e):
				break
			var from_t: int = GridSystem.enemy_closest_tile(state, e, center)
			var dir: Vector2i = GridSystem.direction_toward(state, from_t, center)
			if dir == GridSystem.DIR_NONE:
				break
			var leading: Array[int] = GridSystem.footprint_leading_tiles(state, int(e.get("tile", 0)), int(e.get("size_tiles", 1)), dir)
			if leading.has(-1):
				break
			var blocker: Dictionary = {}
			for lt: int in leading:
				var o: Dictionary = state.get_entity_at_tile(lt)
				if not o.is_empty() and not (str(o.get("kind", "")) == "enemy" and int(o.get("uid", -1)) == euid):
					blocker = o
					break
			if not blocker.is_empty():
				if not GridSystem.is_enemy_rooted(state, e):
					apply_collision_damage("enemy", euid, 100, source_card)
					apply_collision_damage(str(blocker.get("kind", "")), int(blocker.get("uid", -1)), 100, source_card)
				break
			var moved: int = GridSystem.displace_unit_dir(state, "enemy", euid, dir, 1, self, 0, source_card, true)
			if moved <= 0:
				break


func _matches_scope_filter(cdef: Dictionary, flt: String) -> bool:
	if flt == "" or flt == "any":
		return true
	var scope: String = str(cdef.get("scope", ""))
	return scope == flt


func _check_battle_end(after_eot: bool = false) -> void:
	if state.player_hp <= 0:
		state.player_hp = 0
		state.result = "defeat"
		state.phase = "defeat"
		return
	if state.goal_type == "survive_turns":
		if state.get_alive_enemies().is_empty() and not state.survive_cleared_notified:
			state.survive_cleared_notified = true
			state.logs.append("SURVIVE_ENEMIES_CLEARED turn=%d/%d" % [state.turn, state.goal_turns])
			state.push_visual_event({
				"type": "survive_cleared",
				"turn": state.turn,
				"goal_turns": state.goal_turns,
				"message": "清理队已停，闸门仍在充能",
			})
		if state.goal_turns > 0 and ((after_eot and state.turn >= state.goal_turns) or state.turn > state.goal_turns):
			state.result = "victory"
			state.phase = "victory"
		return
	if state.get_alive_enemies().is_empty():
		state.result = "victory"
		state.phase = "victory"
