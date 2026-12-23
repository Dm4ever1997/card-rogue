extends SceneTree

var passed: int = 0
var failed: int = 0
var gd: GameData = null


func _initialize() -> void:
	var loaded: Dictionary = DataLoader.load_all("res://data")
	if not bool(loaded.get("ok", false)):
		push_error("DataLoader failed: %s" % str(loaded.get("errors", [])))
		quit(1)
		return
	gd = loaded["data"] as GameData

	var tests: Array[String] = [
		"test_shuffle_uniformity",
		"test_deterministic_replay_hash",
		"test_zone_conservation_stress",
		"test_op_queue_depth_cap",
		"test_element_shift_and_phase_bonuses",
		"test_overload_and_wild_overdrive",
		"test_weather_rewrite_and_overclock",
		"test_grid_collision_and_friendly_fire",
		"test_tile_upgrades_and_reactions",
		"test_mutations_modules_and_exhaust",
		"test_visual_events_feed",
		"test_2d_grid_and_center_pull",
		"test_enemy_turn_event_boundaries",
		"test_melee_pursuit_ai_and_wall_corner",
		"test_emp_field_and_enemy_residual_terrain",
		"test_move_to_tile_and_forward_lunge",
	]
	for t: String in tests:
		if call(t) != true:
			failed += 1
			push_error("FAIL %s: did not finish (runtime error?)" % t)
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func assert_eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])


func assert_true(cond: bool, label: String) -> void:
	assert_eq(cond, true, label)


func _make_hand_card(engine: BattleEngine, card_id: String, muts: Array[String] = []) -> CardInstance:
	var ci: CardInstance = engine._create_card_instance(card_id, muts, engine.state.hand)
	return ci


func _clear_hand_to_discard(engine: BattleEngine) -> void:
	while not engine.state.hand.is_empty():
		var c: CardInstance = engine.state.hand.pop_back() as CardInstance
		engine.state.discard_pile.append(c)


func test_shuffle_uniformity() -> bool:
	var rng: BattleRng = BattleRng.new()
	rng.init_seed(20261222)
	var counts: Dictionary[String, int] = {}
	var trials: int = 24000
	for _i: int in range(trials):
		var arr: Array = [0, 1, 2, 3]
		rng.shuffle_array(arr)
		var key: String = "%d%d%d%d" % [int(arr[0]), int(arr[1]), int(arr[2]), int(arr[3])]
		counts[key] = int(counts.get(key, 0)) + 1
	assert_eq(counts.size(), 24, "all 24 permutations observed")
	var expected: float = float(trials) / 24.0
	var chi2: float = 0.0
	for k: String in counts.keys():
		var diff: float = float(counts[k]) - expected
		chi2 += (diff * diff) / expected
	assert_true(chi2 < 41.6, "shuffle chi-square %.2f < 41.6 (p<0.01)" % chi2)
	return true


func test_deterministic_replay_hash() -> bool:
	var hashes: Array[String] = []
	for _run: int in range(2):
		var eng: BattleEngine = BattleEngine.create_battle(gd, "z1_riot_pair", "catapult", 98765)
		var bot: StrategyBot = StrategyBot.new()
		for _t: int in range(3):
			if eng.state.result != "ongoing":
				break
			bot.play_turn(eng)
		hashes.append(eng.state.compute_state_hash())
	assert_eq(hashes[0], hashes[1], "same seed and actions produce identical state hash")
	return true


func test_zone_conservation_stress() -> bool:
	var cores: Array[String] = ["furnace", "catapult", "singularity", "phase_prism"]
	var total_actions: int = 0
	var violations: int = 0
	for i: int in range(30):
		var core_id: String = cores[i % cores.size()]
		var enc_id: String = "z1_riot_pair" if i % 2 == 0 else "z1_alley_ambush"
		var eng: BattleEngine = BattleEngine.create_battle(gd, enc_id, core_id, 1000 + i * 37)
		var rng: BattleRng = BattleRng.new()
		rng.init_seed(5000 + i)
		var turns: int = 0
		while eng.state.result == "ongoing" and turns < 20:
			turns += 1
			var safety: int = 0
			while eng.state.result == "ongoing" and safety < 15:
				safety += 1
				var played: bool = false
				var hand_copy: Array[CardInstance] = []
				for c: CardInstance in eng.state.hand:
					hand_copy.append(c)
				for ci: CardInstance in hand_copy:
					var alive: Array[Dictionary] = eng.state.get_alive_enemies()
					var tgt: Dictionary = {}
					if not alive.is_empty():
						tgt["enemy_uid"] = int(alive[0].get("uid", -1))
						tgt["tile"] = int(alive[0].get("tile", 3))
					var chk: Dictionary = eng.can_play_card(ci.instance_id, tgt)
					if not bool(chk.get("ok", false)):
						# Try empty tile for wall
						for et: int in range(eng.state.grid_size):
							if eng.state.get_entity_at_tile(et).is_empty():
								tgt["tile"] = et
								break
						chk = eng.can_play_card(ci.instance_id, tgt)
					if bool(chk.get("ok", false)):
						eng.play_card(ci.instance_id, tgt)
						total_actions += 1
						played = true
						var errs: Array[String] = eng.state.check_zone_invariant()
						if not errs.is_empty():
							violations += 1
							push_error("Zone violation: %s" % str(errs))
						break
				if not played:
					break
			if eng.state.result == "ongoing":
				var disc: Array[int] = []
				if eng.state.hand.size() > 0:
					disc.append(eng.state.hand[0].instance_id)
				eng.end_turn(disc)
				total_actions += 1
				var errs_end: Array[String] = eng.state.check_zone_invariant()
				if not errs_end.is_empty():
					violations += 1
					push_error("Zone violation after end_turn: %s" % str(errs_end))
	assert_true(total_actions > 200, "stress test ran many actions (%d)" % total_actions)
	assert_eq(violations, 0, "zero zone conservation violations")
	return true


func test_op_queue_depth_cap() -> bool:
	var eng: BattleEngine = BattleEngine.create_battle(gd, "z1_riot_pair", "furnace", 11)
	var q: Array[Dictionary] = [{ "op": "loop_test" }]
	var steps: int = eng.run_op_queue(q, {})
	assert_eq(steps, 100, "queue halts exactly at 100 steps")
	var found_log: bool = false
	for l: String in eng.state.logs:
		if l.contains("TRIGGER_LOOP_CAP"):
			found_log = true
			break
	assert_true(found_log, "TRIGGER_LOOP_CAP logged")
	return true


func test_element_shift_and_phase_bonuses() -> bool:
	var eng: BattleEngine = BattleEngine.create_battle(gd, "z1_riot_pair", "catapult", 42)
	eng.state.current_weather_id = "calm"
	eng.state.ep = 4
	eng.state.current_element = "kinetic"

	# Illegal same-element shift spends 0 EP
	var bad: Dictionary = eng.shift_element("kinetic")
	assert_eq(bool(bad.get("ok", false)), false, "same element shift rejected")
	assert_eq(eng.state.ep, 4, "no EP spent on rejected shift")

	# Valid 1 EP shift to thermal triggers flare and burns ticked
	var enemies: Array[Dictionary] = eng.state.get_alive_enemies()
	var e0: Dictionary = enemies[0]
	var e0_uid: int = int(e0.get("uid", -1))
	e0["statuses"] = { "burn": { "value": 300, "turns": 2 } }
	var hp_before: int = int(e0.get("hp", 0))
	var ok_shift: Dictionary = eng.shift_element("thermal")
	assert_eq(bool(ok_shift.get("ok", false)), true, "shift kinetic->thermal ok")
	assert_eq(eng.state.ep, 3, "shift costs 1 EP")
	assert_eq(eng.state.active_phase_bonus, "flare", "flare active")
	assert_eq(int(e0.get("hp", 0)), hp_before - 300, "flare ticks burn immediately")
	assert_eq(int(((e0.get("statuses", {}) as Dictionary)["burn"] as Dictionary).get("turns", 0)), 2, "flare does not consume burn turns")

	# Aurora gives 0 EP shift & 2x bonus
	eng.state.current_weather_id = "aurora"
	eng.state.ep = 1
	var au: Dictionary = eng.shift_element("kinetic")
	assert_eq(bool(au.get("ok", false)), true, "aurora shift ok")
	assert_eq(eng.state.ep, 1, "aurora shift costs 0 EP")
	assert_eq(eng.state.phase_bonus_mult, 2, "aurora doubles phase bonus")

	# tri_prism dual element resolve executes both kinetic push and thermal fire tile
	eng.state.current_element = "thermal"
	eng.state.previous_element = "kinetic"
	eng.state.shifted_this_turn = true
	eng.state.tile_effects[int(e0.get("tile", 3))] = {}
	eng.state.ep = 4
	var prism: CardInstance = _make_hand_card(eng, "tri_prism")
	eng.state.current_weather_id = "calm"
	eng.state.active_phase_bonus = ""
	var prev_tile: int = int(e0.get("tile", 3))
	eng.state.enemies[1]["alive"] = false
	var pr_res: Dictionary = eng.play_card(prism.instance_id, { "enemy_uid": e0_uid })
	assert_eq(bool(pr_res.get("ok", false)), true, "tri_prism plays")
	assert_true(int(e0.get("tile", 0)) > prev_tile, "tri_prism applied kinetic push")
	var fire_after: String = str(eng.state.tile_effects[int(e0.get("tile", 3))].get("kind", ""))
	assert_eq(fire_after, "fire", "tri_prism applied thermal fire tile")

	# Element lock blocks shift
	eng.state.element_lock_turns = 2
	var locked_res: Dictionary = eng.shift_element("gravity")
	assert_eq(bool(locked_res.get("ok", false)), false, "element lock blocks shift")
	assert_eq(str(locked_res.get("reason", "")), "element_locked", "reason is element_locked")
	return true


func test_overload_and_wild_overdrive() -> bool:
	var eng: BattleEngine = BattleEngine.create_battle(gd, "z1_riot_pair", "furnace", 77)
	eng.state.current_weather_id = "calm"
	eng.state.current_element = "thermal"
	eng.state.player_shield = 1000
	var e0: Dictionary = eng.state.enemies[0]
	var _e0_uid: int = int(e0.get("uid", -1))
	e0["hp"] = 5000
	e0["shield"] = 0
	e0["weak"] = ""
	e0["resist"] = ""
	e0["tile"] = 9 # (3,1): Manhattan 2 from the player at tile 7 (1,1)
	eng.state.enemies[1]["alive"] = false

	# Critical zone (+35% element dmg)
	eng.state.overload = 7000
	assert_eq(eng.state.is_critical(), true, "7000 is critical")
	var crit_dmg: int = eng.compute_damage(e0, 1000, "element", "thermal", 100, 100, 100)
	assert_eq(crit_dmg, 1350, "critical gives +35% element dmg")

	# Trigger Wild Overdrive at 10000
	_clear_hand_to_discard(eng)
	var hand_before: int = eng.state.hand.size()
	var e0_hp_before: int = int(e0.get("hp", 0))
	eng.add_overload(3000)
	assert_eq(eng.state.in_overdrive, true, "entered wild overdrive")
	assert_eq(eng.state.player_shield, 0, "overdrive shatters shield")
	assert_eq(eng.state.shield_blocked_until_turn_start, true, "shield blocked")
	assert_true(int(e0.get("hp", 0)) < e0_hp_before, "shockwave hit adjacent enemy")
	assert_eq(eng.state.hand.size(), hand_before + 2, "overdrive drew 2 cards")

	# Shield op blocked during overdrive
	eng.gain_player_shield(900)
	assert_eq(eng.state.player_shield, 0, "cannot gain shield during overdrive")

	# Cost -1 and dmg x2 during overdrive
	var c_focus: CardInstance = _make_hand_card(eng, "focus")
	assert_eq(eng.get_effective_card_cost(c_focus), 2, "focus cost reduced 3->2 in overdrive")
	var od_dmg: int = eng.compute_damage(e0, 1000, "element", "thermal", 100, 100, 100)
	assert_eq(od_dmg, 2000, "overdrive doubles outgoing dmg")

	# Enemy hit x2 during overdrive; end of turn resets overload & adds overheat_residue
	eng.state.player_tile = 1
	e0["tile"] = 2
	e0["action_index"] = 0
	var hp_pre_enemy: int = eng.state.player_hp
	eng.end_turn([])
	assert_eq(eng.state.player_hp, hp_pre_enemy - 1800, "enemy 900 hit deals 1800 in overdrive")
	assert_eq(eng.state.in_overdrive, false, "overdrive cleared next turn")
	assert_eq(eng.state.overload, 0, "overload reset to 0")
	var has_residue: bool = false
	for ci: CardInstance in eng.state.draw_pile:
		if ci.card_id == "overheat_residue":
			has_residue = true
	for ci2: CardInstance in eng.state.hand:
		if ci2.card_id == "overheat_residue":
			has_residue = true
	for ci3: CardInstance in eng.state.discard_pile:
		if ci3.card_id == "overheat_residue":
			has_residue = true
	assert_true(has_residue, "overheat_residue added to deck")

	# Residue in hand hurts player 400 ignore shield at end of turn
	_clear_hand_to_discard(eng)
	_make_hand_card(eng, "overheat_residue")
	eng.state.player_shield = 1000
	e0["tile"] = 5
	var hp_pre_res: int = eng.state.player_hp
	eng.end_turn([])
	assert_eq(eng.state.player_hp, hp_pre_res - 400, "residue in hand deals 400 ignore shield")
	return true


func test_weather_rewrite_and_overclock() -> bool:
	var mod_ids: Array[String] = ["weather_harmonizer"]
	var eng: BattleEngine = BattleEngine.create_battle(gd, "z1_riot_pair", "furnace", 101, [], mod_ids)
	assert_eq(eng.state.get_weather_forecast().size(), 4, "forecast has 4 slots")

	# Harmonizer keeps previous weather when rewriting to a different weather
	eng.state.current_weather_id = "gale"
	eng.rewrite_weather("heatwave", 0, 2, true)
	assert_eq(eng.state.current_weather_id, "heatwave", "rewrote to heatwave")
	assert_eq(eng.state.secondary_weather_id, "gale", "harmonizer kept gale as secondary")
	var eff: Dictionary = eng.state.get_effective_weather_dict()
	var mults: Dictionary = eff.get("element_mult_pct", {}) as Dictionary
	assert_eq(int(mults.get("thermal", 100)), 200, "thermal 200% from heatwave")
	assert_eq(int(mults.get("kinetic", 100)), 200, "kinetic 200% retained from gale")

	# Rewriting same weather triggers overclock
	eng.rewrite_weather("heatwave", 0, 2, true)
	assert_eq(eng.state.weather_overclock_id, "solar_storm", "heatwave+heatwave -> solar_storm")
	var eff2: Dictionary = eng.state.get_effective_weather_dict()
	var m2: Dictionary = eff2.get("element_mult_pct", {}) as Dictionary
	assert_eq(int(m2.get("thermal", 100)), 300, "solar_storm thermal 300%")

	# Lock & advance weather
	eng.state.weather_lock_turns = 2
	var fc: Array[String] = eng.state.get_weather_forecast()
	assert_eq(fc[0], "solar_storm", "locked slot 0")
	assert_eq(fc[1], "solar_storm", "locked slot 1")
	assert_eq(fc[2], "solar_storm", "locked slot 2")
	var prev_next: String = eng.state.weather_queue[0]
	eng.run_op_queue([{ "op": "advance_weather", "steps": 1 }], {})
	assert_eq(eng.state.current_weather_id, prev_next, "advance_weather popped queue head")
	return true


func test_grid_collision_and_friendly_fire() -> bool:
	# 1. Chain collision + barrel explosion (catapult +200 collision = 600)
	var eng: BattleEngine = BattleEngine.create_battle(gd, "z1_riot_pair", "catapult", 55)
	eng.state.current_weather_id = "calm"
	eng.state.enemies[0]["tile"] = 2
	eng.state.enemies[0]["hp"] = 3000
	eng.state.enemies[1]["tile"] = 3
	eng.state.enemies[1]["hp"] = 3000
	eng.state.obstacles[0]["tile"] = 4
	eng.state.obstacles[0]["hp"] = 400
	var e0_uid: int = int(eng.state.enemies[0].get("uid", -1))
	GridSystem.displace_unit(eng.state, "enemy", e0_uid, 2, eng)
	assert_eq(bool(eng.state.obstacles[0].get("alive", true)), false, "barrel exploded on collision")
	assert_true(int(eng.state.enemies[0].get("hp", 3000)) < 3000, "e0 took collision damage")
	assert_true(int(eng.state.enemies[1].get("hp", 3000)) < 3000, "e1 took chain collision + barrel dmg")

	# 2. 2-tile boss_sweeper wall slam
	var b_eng: BattleEngine = BattleEngine.create_battle(gd, "z1_boss_sweeper", "furnace", 66)
	b_eng.state.current_weather_id = "calm"
	b_eng.state.enemies[1]["alive"] = false
	var boss: Dictionary = b_eng.state.enemies[0]
	var boss_uid: int = int(boss.get("uid", -1))
	boss["tile"] = 3 # occupies 3, 4; moving +2 hits wall at 6 after 1 tile
	var b_hp_before: int = int(boss.get("hp", 0))
	var b_sh_before: int = int(boss.get("shield", 0))
	var moved: int = GridSystem.displace_unit(b_eng.state, "enemy", boss_uid, 2, b_eng)
	assert_eq(moved, 1, "2-tile boss moved 1 tile before hitting wall")
	assert_eq(int(boss.get("tile", 0)), 4, "2-tile boss now at 4..5")
	assert_eq(int(boss.get("hp", 0)) + int(boss.get("shield", 0)), b_hp_before + b_sh_before - 400, "boss took 400 wall slam dmg")

	# 3. Friendly fire: riot_unit A (tile 3, front_2 -> hits 1, 2) hits riot_unit B placed at tile 2
	var f_eng: BattleEngine = BattleEngine.create_battle(gd, "z1_riot_pair", "furnace", 88)
	f_eng.state.current_weather_id = "calm"
	f_eng.state.player_tile = 0
	f_eng.state.enemies[0]["tile"] = 2
	f_eng.state.enemies[0]["hp"] = 2000
	f_eng.state.enemies[0]["shield"] = 0
	f_eng.state.enemies[0]["action_index"] = 1 # shield only
	f_eng.state.enemies[1]["tile"] = 3
	f_eng.state.enemies[1]["action_index"] = 0 # front_2, friendly_fire=true, dmg=900
	f_eng.state.enemies[1]["planned_pursuit"] = false
	f_eng.state.obstacles[0]["alive"] = false
	f_eng.end_turn([])
	assert_eq(int(f_eng.state.enemies[0].get("hp", 0)), 1900, "e0 took 100 overflow from 900 friendly fire vs 800 shield")
	assert_eq(int(f_eng.state.enemies[0].get("shield", 0)), 0, "e0 shield absorbed 800 friendly fire")
	return true


func test_tile_upgrades_and_reactions() -> bool:
	var eng: BattleEngine = BattleEngine.create_battle(gd, "z1_riot_pair", "furnace", 99)
	eng.state.current_weather_id = "calm"
	for i: int in range(6):
		eng.state.tile_effects[i] = {}
	eng.state.enemies[0]["tile"] = 3
	eng.state.enemies[0]["hp"] = 5000
	eng.state.enemies[1]["tile"] = 5
	eng.state.enemies[1]["hp"] = 5000
	eng.state.obstacles[0]["alive"] = false

	# fire + fire -> lava
	GridSystem.place_tile(eng.state, 1, "fire", 2, eng, false)
	GridSystem.place_tile(eng.state, 1, "fire", 2, eng, false)
	assert_eq(str(eng.state.tile_effects[1].get("kind", "")), "lava", "fire+fire -> lava")

	# gravity_well + gravity_well -> singularity_well
	GridSystem.place_tile(eng.state, 2, "gravity_well", 2, eng, false)
	GridSystem.place_tile(eng.state, 2, "gravity_well", 2, eng, false)
	assert_eq(str(eng.state.tile_effects[2].get("kind", "")), "singularity_well", "well+well -> singularity_well")

	# accel_rail + accel_rail -> tier 2 hyper_rail
	GridSystem.place_tile(eng.state, 4, "accel_rail", 3, eng, false)
	GridSystem.place_tile(eng.state, 4, "accel_rail", 3, eng, false)
	assert_eq(int(eng.state.tile_effects[4].get("tier", 1)), 2, "rail+rail -> tier 2")

	# fire ∩ oxygen -> deflagration (1000 ignore shield)
	GridSystem.place_tile(eng.state, 3, "oxygen", 3, eng, false)
	var hp_pre_def: int = int(eng.state.enemies[0].get("hp", 0))
	GridSystem.place_tile(eng.state, 3, "fire", 2, eng, false)
	assert_eq(int(eng.state.enemies[0].get("hp", 0)), hp_pre_def - 1000, "deflagration dealt 1000 ignore shield")

	# fire ∩ gravity_well -> molten_cage
	GridSystem.place_tile(eng.state, 0, "fire", 2, eng, false)
	GridSystem.place_tile(eng.state, 0, "gravity_well", 2, eng, false)
	assert_eq(bool(eng.state.tile_effects[0].get("molten_cage", false)), true, "fire+well -> molten_cage")

	# ember_trail: pushing burning enemy leaves fire behind
	eng.state.tile_effects[3] = {}
	eng.state.tile_effects[4] = {}
	eng.state.enemies[0]["tile"] = 3
	eng.state.enemies[0]["statuses"] = { "burn": { "value": 200, "turns": 2 } }
	GridSystem.displace_unit(eng.state, "enemy", int(eng.state.enemies[0].get("uid", -1)), 1, eng)
	assert_eq(str(eng.state.tile_effects[3].get("kind", "")), "fire", "ember_trail left fire at tile 3")

	# heavy_pinball: pushing enemy into gravity well deals 150% collision dmg + weaken
	eng.state.tile_effects[2] = {}
	GridSystem.place_tile(eng.state, 2, "gravity_well", 2, eng, false)
	eng.state.enemies[0]["tile"] = 3
	eng.state.enemies[0]["shield"] = 0
	eng.state.enemies[0]["statuses"] = {}
	var hp_pre_pin: int = int(eng.state.enemies[0].get("hp", 0))
	GridSystem.displace_unit(eng.state, "enemy", int(eng.state.enemies[0].get("uid", -1)), -1, eng)
	# 200 well entry + 600 heavy pinball (400 * 150%) = 800
	assert_eq(int(eng.state.enemies[0].get("hp", 0)), hp_pre_pin - 800, "heavy_pinball dealt 200 entry + 600 collision")
	assert_true((eng.state.enemies[0].get("statuses", {}) as Dictionary).has("weaken"), "heavy_pinball applied weaken")

	# anchor_tremor: pushing/pulling an already-rooted enemy deals 250 tremor and no free weaken
	eng.state.enemies[0]["statuses"] = {}
	var hp_pre_tremor: int = int(eng.state.enemies[0].get("hp", 0))
	var react_pre_tremor: int = eng.state.stats_reactions
	GridSystem.displace_unit(eng.state, "enemy", int(eng.state.enemies[0].get("uid", -1)), -1, eng)
	assert_eq(hp_pre_tremor - int(eng.state.enemies[0].get("hp", 0)), 250, "anchor_tremor dealt 250 direct dmg")
	assert_eq((eng.state.enemies[0].get("statuses", {}) as Dictionary).has("weaken"), false, "anchor_tremor does not apply weaken")
	assert_eq(eng.state.stats_reactions, react_pre_tremor, "anchor_tremor does not increment stats_reactions")

	# collapse stacks cap at 4
	var s_eng: BattleEngine = BattleEngine.create_battle(gd, "z1_riot_pair", "singularity", 102)
	s_eng.state.enemies[0]["statuses"] = {}
	for _k: int in range(6):
		GridSystem._add_collapse_stack(s_eng.state.enemies[0], 1)
	var c_st: Dictionary = (s_eng.state.enemies[0].get("statuses", {}) as Dictionary).get("collapse", {}) as Dictionary
	assert_eq(int(c_st.get("value", 0)), 4, "collapse stacks capped at 4")
	return true


func test_mutations_modules_and_exhaust() -> bool:
	var mods: Array[String] = ["opening_wells", "collision_refund", "overdrive_reactor"]
	var eng: BattleEngine = BattleEngine.create_battle(gd, "z1_riot_pair", "catapult", 123, [], mods)
	eng.state.current_weather_id = "calm"
	# opening_wells placed gravity_well under enemies at tile 9 and 15 (2D 6x3)
	assert_eq(str(eng.state.tile_effects[9].get("kind", "")), "gravity_well", "opening_wells tile 9")
	assert_eq(str(eng.state.tile_effects[15].get("kind", "")), "gravity_well", "opening_wells tile 15")

	# field_patch exhausts after play (player_max_hp is 6500)
	eng.state.player_hp = 4000
	eng.state.ep = 4
	var fp: CardInstance = _make_hand_card(eng, "field_patch")
	var exh_before: int = eng.state.exhaust_pile.size()
	eng.play_card(fp.instance_id, {})
	assert_eq(eng.state.player_hp, 5500, "field_patch healed 1500")
	assert_eq(eng.state.exhaust_pile.size(), exh_before + 1, "field_patch moved to exhaust_pile")

	# echo mutation replays hard_shell twice (850 * 2 = 1700)
	eng.state.player_shield = 0
	var mut_echo: Array[String] = ["echo"]
	var hs: CardInstance = _make_hand_card(eng, "hard_shell", mut_echo)
	eng.play_card(hs.instance_id, {})
	assert_eq(eng.state.player_shield, 1700, "echo hard_shell grants 1700 shield")

	# charged_retain +40% per retain turn (isolate from catapult well collision)
	var mut_ret: Array[String] = ["charged_retain"]
	var cr: CardInstance = _make_hand_card(eng, "pulse", mut_ret)
	cr.retain_turns = 2
	eng.state.current_element = "kinetic"
	for ti: int in range(eng.state.grid_size):
		eng.state.tile_effects[ti] = {}
	eng.state.obstacles[0]["alive"] = false
	eng.state.enemies[0]["weak"] = ""
	eng.state.enemies[0]["resist"] = ""
	eng.state.enemies[0]["hp"] = 3000
	eng.state.enemies[0]["shield"] = 0
	eng.state.enemies[0]["tile"] = 2
	eng.state.enemies[1]["alive"] = false
	var hp_pre_cr: int = int(eng.state.enemies[0].get("hp", 0))
	eng.state.ep = 2
	eng.play_card(cr.instance_id, { "enemy_uid": int(eng.state.enemies[0].get("uid", -1)) })
	# 500 * 1.8 = 900 dmg
	assert_eq(hp_pre_cr - int(eng.state.enemies[0].get("hp", 0)), 900, "charged_retain 2 turns gives 180% dmg")

	# vent_discard mutation (place enemy out of range so shield isn't consumed by attack)
	eng.state.overload = 5000
	eng.state.player_shield = 0
	eng.state.enemies[0]["tile"] = 5
	eng.state.enemies[0]["action_index"] = 1 # shield only
	var mut_vd: Array[String] = ["vent_discard"]
	var vd: CardInstance = _make_hand_card(eng, "insulation_tape", mut_vd)
	eng.end_turn([vd.instance_id])
	assert_eq(eng.state.overload, 3500, "vent_discard reduced overload by 1500")
	assert_eq(eng.state.player_shield, 400, "vent_discard granted 400 shield")

	# phase_zero reduces cost by 1 after shifting
	var mut_pz: Array[String] = ["phase_zero"]
	var pz: CardInstance = _make_hand_card(eng, "hard_shell", mut_pz)
	eng.state.shifted_this_turn = true
	assert_eq(eng.get_effective_card_cost(pz), 0, "phase_zero lowers cost to 0 after shift")

	# collision_refund grants +1 EP up to 2 times per turn
	eng.state.ep = 0
	eng.state.catapult_triggered_this_turn = true
	eng.state.collision_refund_used = 0
	eng.apply_collision_damage("enemy", int(eng.state.enemies[0].get("uid", -1)), 100)
	eng.apply_collision_damage("enemy", int(eng.state.enemies[0].get("uid", -1)), 100)
	eng.apply_collision_damage("enemy", int(eng.state.enemies[0].get("uid", -1)), 100)
	assert_eq(eng.state.ep, 2, "collision_refund capped at 2 EP/turn")

	# overdrive_reactor boosts shockwave 250% (1000 dmg; isolate from tiles/obstacles)
	for ti2: int in range(eng.state.grid_size):
		eng.state.tile_effects[ti2] = {}
	eng.state.enemies[0]["alive"] = true
	eng.state.enemies[0]["hp"] = 3000
	eng.state.enemies[0]["shield"] = 0
	eng.state.enemies[0]["tile"] = 2
	eng.state.player_tile = 1
	var hp_pre_or: int = int(eng.state.enemies[0].get("hp", 0))
	eng.state.overload = 10000
	eng.add_overload(0)
	assert_eq(hp_pre_or - int(eng.state.enemies[0].get("hp", 0)), 1000, "overdrive_reactor shockwave deals 1000")
	return true


func test_visual_events_feed() -> bool:
	var eng: BattleEngine = BattleEngine.create_battle(gd, "z1_riot_pair", "catapult", 777)
	var h_before: String = eng.state.compute_state_hash()
	eng.drain_visual_events()
	eng.state.current_weather_id = "calm"
	eng.state.ep = 4
	eng.state.current_element = "kinetic"
	eng.shift_element("thermal")
	var evs1: Array[Dictionary] = eng.drain_visual_events()
	assert_true(evs1.size() >= 1, "shift emitted visual event")
	assert_eq(str(evs1[0].get("type", "")), "shift", "event type is shift")
	assert_eq(eng.drain_visual_events().size(), 0, "drain clears visual_events")

	# Verify deterministic hash unaffected by draining visual events
	var eng_a: BattleEngine = BattleEngine.create_battle(gd, "z1_riot_pair", "furnace", 333)
	var eng_b: BattleEngine = BattleEngine.create_battle(gd, "z1_riot_pair", "furnace", 333)
	eng_a.drain_visual_events()
	assert_eq(eng_a.state.compute_state_hash(), eng_b.state.compute_state_hash(), "visual_events excluded from replay hash")

	# Verify collision + move + damage + overdrive emit visual events
	eng.state.enemies[0]["tile"] = 3
	eng.state.enemies[0]["hp"] = 3000
	eng.state.enemies[0]["shield"] = 0
	eng.state.enemies[1]["alive"] = false
	eng.state.obstacles[0]["alive"] = false
	GridSystem.displace_unit(eng.state, "enemy", int(eng.state.enemies[0].get("uid", -1)), 4, eng)
	eng.add_overload(10000)
	var evs2: Array[Dictionary] = eng.drain_visual_events()
	var seen_types: Dictionary[String, bool] = {}
	for ev: Dictionary in evs2:
		seen_types[str(ev.get("type", ""))] = true
	assert_true(seen_types.has("move"), "move visual event emitted")
	assert_true(seen_types.has("collision"), "collision visual event emitted")
	assert_true(seen_types.has("damage"), "damage visual event emitted")
	assert_true(seen_types.has("overdrive"), "overdrive visual event emitted")
	assert_true(h_before.length() > 0, "hash non-empty")
	return true



func _fresh_2d_engine(enc_id: String, core_id: String, seed_val: int) -> BattleEngine:
	var eng: BattleEngine = BattleEngine.create_battle(gd, enc_id, core_id, seed_val)
	eng.state.current_weather_id = "calm"
	eng.state.weather_overclock_id = ""
	eng.state.weather_overclock_turns = 0
	for ti: int in range(eng.state.grid_size):
		eng.state.tile_effects[ti] = {}
	for o: Dictionary in eng.state.obstacles:
		o["alive"] = false
	for e: Dictionary in eng.state.enemies:
		e["hp"] = 6000
		e["max_hp"] = 6000
		e["shield"] = 0
		e["statuses"] = {}
	eng.drain_visual_events()
	return eng


func test_2d_grid_and_center_pull() -> bool:
	# --- Coordinates & layout ---
	var eng: BattleEngine = _fresh_2d_engine("z1_alley_ambush", "furnace", 2026)
	var st: BattleState = eng.state
	assert_eq(st.grid_width, 6, "2D grid width 6")
	assert_eq(st.grid_height, 3, "2D grid height 3")
	assert_eq(st.grid_size, 18, "2D grid size 18")
	assert_eq(st.tile_effects.size(), 18, "18 tile effect slots")
	assert_eq(st.player_tile, 7, "player starts at tile 7 (x=1, y=1)")
	assert_eq(GridSystem.tile_of(st, 1, 1), 7, "tile_of(1,1) == 7")
	assert_eq(GridSystem.tile_of(st, 6, 0), -1, "tile_of off-grid == -1")
	assert_eq(GridSystem.xy_of(st, 15), Vector2i(3, 2), "xy_of(15) == (3,2)")
	assert_eq(GridSystem.manhattan(st, 7, 15), 3, "manhattan(7,15) == 3")
	assert_true(GridSystem.are_adjacent(st, 7, 13), "7 and 13 are vertically adjacent")
	assert_true(not GridSystem.are_adjacent(st, 5, 6), "5 and 6 are NOT adjacent (row wrap)")
	assert_eq(GridSystem.neighbors4(st, 0).size(), 2, "corner tile has 2 neighbours")
	assert_eq(GridSystem.neighbors4(st, 7).size(), 4, "centre tile has 4 neighbours")
	assert_eq(GridSystem.tiles_in_radius(st, 7, 1).size(), 5, "radius-1 diamond has 5 tiles")
	assert_eq(GridSystem.step(st, 5, GridSystem.DIR_RIGHT), -1, "stepping right off column 5 hits the wall")
	assert_eq(GridSystem.direction_to(st, 7, 9), GridSystem.DIR_RIGHT, "direction 7->9 is right")
	assert_eq(GridSystem.direction_to(st, 9, 15), GridSystem.DIR_DOWN, "direction 9->15 is down")

	# --- Range bands use 2D Manhattan distance ---
	assert_true(GridSystem.is_in_range(st, "close", 15, 1), "close reaches front column (3,2) from centre")
	assert_true(not GridSystem.is_in_range(st, "close", 17, 1), "close does not reach (5,2)")
	assert_true(GridSystem.is_in_range(st, "mid", 17, 1), "mid reaches (5,2) from centre")

	# --- 4-way displacement, walls ---
	var e0: Dictionary = st.enemies[0]
	var e1: Dictionary = st.enemies[1]
	var e0_uid: int = int(e0.get("uid", -1))
	e1["alive"] = false
	e0["tile"] = 9
	var mv_down: int = GridSystem.displace_unit_dir(st, "enemy", e0_uid, GridSystem.DIR_DOWN, 1, eng)
	assert_eq(mv_down, 1, "enemy moved down 1")
	assert_eq(int(e0.get("tile", 0)), 15, "enemy now at tile 15 (front row)")
	var hp_wall: int = int(e0.get("hp", 0))
	var mv_wall: int = GridSystem.displace_unit_dir(st, "enemy", e0_uid, GridSystem.DIR_DOWN, 1, eng)
	assert_eq(mv_wall, 0, "front-row enemy cannot move further down")
	assert_eq(hp_wall - int(e0.get("hp", 0)), 400, "bottom wall slam deals 400 collision dmg")
	assert_eq(GridSystem.displace_unit(st, "enemy", e0_uid, 1, eng), 1, "legacy displace_unit moves right")
	assert_eq(int(e0.get("tile", 0)), 16, "legacy wrapper moved to tile 16")

	# --- push / pull default directions & explicit direction ---
	e0["tile"] = 9
	eng.state.active_phase_bonus = ""
	var ctx: Dictionary = { "target_enemy_uid": e0_uid, "target_tile": -1, "element": "universal", "scope": "universal" }
	eng.run_op_queue([{ "op": "push", "value": 1, "target": "enemy" }] as Array[Dictionary], ctx)
	assert_eq(int(e0.get("tile", 0)), 10, "push defaults to away from player (right)")
	eng.run_op_queue([{ "op": "pull", "value": 1, "target": "enemy" }] as Array[Dictionary], ctx)
	assert_eq(int(e0.get("tile", 0)), 9, "pull defaults to toward player (left)")
	eng.run_op_queue([{ "op": "push", "value": 1, "target": "enemy", "direction": "up" }] as Array[Dictionary], ctx)
	assert_eq(int(e0.get("tile", 0)), 3, "push with direction up moves to back row")

	# --- move_self toward/away from nearest enemy ---
	e0["tile"] = 9
	st.player_tile = 7
	eng.run_op_queue([{ "op": "move_self", "delta": 1 }] as Array[Dictionary], ctx)
	assert_eq(st.player_tile, 8, "move_self +1 steps toward nearest enemy")
	eng.run_op_queue([{ "op": "move_self", "delta": -2 }] as Array[Dictionary], ctx)
	assert_eq(st.player_tile, 6, "move_self -2 retreats away from nearest enemy")
	eng.run_op_queue([{ "op": "move_self", "delta": 1, "direction": "down" }] as Array[Dictionary], ctx)
	assert_eq(st.player_tile, 12, "move_self with direction down changes row")
	st.player_tile = 7

	# --- 2D enemy intents ---
	var act_f2: Dictionary = { "range_pattern": "front_2" }
	var f2_mid: Array[int] = GridSystem.compute_enemy_intent_tiles(st, e0, act_f2)
	assert_true(f2_mid.has(7) and f2_mid.has(8) and f2_mid.has(2) and f2_mid.has(14), "front_2 from (3,1) covers 8, 7, 2, 14")
	e0["tile"] = 15
	var f2_low: Array[int] = GridSystem.compute_enemy_intent_tiles(st, e0, act_f2)
	assert_true(not f2_low.has(7), "front_2 from (3,2) misses player at (1,1)")
	assert_true(f2_low.has(13) and f2_low.has(14) and f2_low.has(8), "front_2 from (3,2) covers 14, 13, 8")
	var row_t: Array[int] = GridSystem.compute_enemy_intent_tiles(st, e0, { "range_pattern": "row" })
	assert_eq(row_t.size(), 5, "row pattern covers the rest of the enemy row")
	var prow_t: Array[int] = GridSystem.compute_enemy_intent_tiles(st, e0, { "range_pattern": "player_row" })
	assert_true(prow_t.has(7) and prow_t.size() == 6, "player_row covers the full player row")
	var pcol_t: Array[int] = GridSystem.compute_enemy_intent_tiles(st, e0, { "range_pattern": "player_col" })
	assert_eq(pcol_t, [1, 7, 13] as Array[int], "player_col covers the player column")
	var adj_t: Array[int] = GridSystem.compute_enemy_intent_tiles(st, e0, { "range_pattern": "player_and_adj" })
	assert_eq(adj_t.size(), 5, "player_and_adj covers player + 4 neighbours")

	# --- 2-tile boss: same-row footprint, vertical moves, blocked chain ---
	var b_eng: BattleEngine = _fresh_2d_engine("z1_boss_sweeper", "furnace", 66)
	var bs: BattleState = b_eng.state
	var boss: Dictionary = bs.enemies[0]
	var mortar: Dictionary = bs.enemies[1]
	var boss_uid: int = int(boss.get("uid", -1))
	assert_eq(GridSystem.enemy_footprint(bs, boss), [9, 10] as Array[int], "boss footprint is 9,10 (same row)")
	assert_eq(str(bs.get_entity_at_tile(10).get("kind", "")), "enemy", "boss occupies tile 10")
	assert_true(bs.get_entity_at_tile(11).is_empty(), "boss does not occupy tile 11")
	assert_true(not GridSystem.can_place_footprint(bs, 5, 2), "2-wide footprint at column 5 would cross the row edge")
	mortar["tile"] = 4
	var b_mv: int = GridSystem.displace_unit_dir(bs, "enemy", boss_uid, GridSystem.DIR_DOWN, 1, b_eng)
	assert_eq(b_mv, 1, "boss moved down 1 as a whole")
	assert_eq(int(boss.get("tile", 0)), 15, "boss now spans 15,16")
	GridSystem.displace_unit_dir(bs, "enemy", boss_uid, GridSystem.DIR_UP, 1, b_eng)
	var m_hp: int = int(mortar.get("hp", 0))
	var b_up: int = GridSystem.displace_unit_dir(bs, "enemy", boss_uid, GridSystem.DIR_UP, 1, b_eng)
	assert_eq(b_up, 0, "boss blocked by mortar on the back row")
	assert_eq(int(boss.get("tile", 0)), 9, "boss stays on 9,10 after blocked step")
	assert_true(int(mortar.get("hp", 0)) < m_hp, "blocking mortar took collision damage")

	# --- pull_to_center: micro_well gathers enemies into the well ---
	var g_eng: BattleEngine = _fresh_2d_engine("z1_alley_ambush", "singularity", 4242)
	var gs: BattleState = g_eng.state
	var g0: Dictionary = gs.enemies[0]
	var g1: Dictionary = gs.enemies[1]
	g0["tile"] = 4
	g1["tile"] = 16
	gs.current_element = "gravity"
	gs.ep = 4
	var mw: CardInstance = _make_hand_card(g_eng, "micro_well")
	var g0_hp: int = int(g0.get("hp", 0))
	var g1_hp: int = int(g1.get("hp", 0))
	var mw_res: Dictionary = g_eng.play_card(mw.instance_id, { "tile": 10 })
	assert_eq(bool(mw_res.get("ok", false)), true, "micro_well plays on an empty centre tile")
	assert_eq(str(gs.tile_effects[10].get("kind", "")), "gravity_well", "micro_well placed the well at tile 10")
	assert_eq(int(g0.get("tile", 0)), 10, "nearest enemy dragged into the well centre")
	assert_eq(int(g1.get("tile", 0)), 16, "second enemy blocked by the gathered enemy")
	assert_true(int(g0.get("hp", 0)) < g0_hp and int(g1.get("hp", 0)) < g1_hp, "gather collision damaged both enemies")

	# --- pull_to_center never passes the centre ---
	var c_eng: BattleEngine = _fresh_2d_engine("z1_alley_ambush", "furnace", 99)
	var cs: BattleState = c_eng.state
	cs.enemies[1]["alive"] = false
	var c0: Dictionary = cs.enemies[0]
	c0["tile"] = 10
	var c_ctx: Dictionary = { "target_enemy_uid": -1, "target_tile": -1, "element": "universal", "scope": "universal" }
	c_eng.run_op_queue([{ "op": "pull_to_center", "center": "player", "radius": 3, "steps": 5, "target": "all_enemies" }] as Array[Dictionary], c_ctx)
	assert_eq(int(c0.get("tile", 0)), 8, "pull_to_center stops next to the centre unit")
	assert_eq(cs.player_tile, 7, "centre unit (player) was not displaced")
	var far: Dictionary = c0
	far["tile"] = 5
	c_eng.run_op_queue([{ "op": "pull_to_center", "center": "player", "radius": 2, "steps": 1, "target": "all_enemies" }] as Array[Dictionary], c_ctx)
	assert_eq(int(far.get("tile", 0)), 5, "enemies outside the radius are untouched")
	return true


func test_enemy_turn_event_boundaries() -> bool:
	var eng: BattleEngine = _fresh_2d_engine("z1_riot_pair", "furnace", 3030)
	eng.drain_visual_events()
	eng.end_turn([])
	var evs: Array[Dictionary] = eng.drain_visual_events()
	var starts: Array[int] = []
	var ends: Array[int] = []
	var has_attack: bool = false
	var has_eot: bool = false
	var has_turn_start: bool = false
	var open_uid: int = -1
	var nested_violation: bool = false
	for ev: Dictionary in evs:
		var t: String = str(ev.get("type", ""))
		if t == "enemy_action_start":
			if open_uid != -1:
				nested_violation = true
			open_uid = int(ev.get("uid", -1))
			starts.append(open_uid)
			assert_true(ev.has("enemy_name") and ev.has("action_name") and ev.has("intent_tiles") and ev.has("action_kind"), "enemy_action_start has metadata")
		elif t == "enemy_action_end":
			if open_uid != int(ev.get("uid", -1)):
				nested_violation = true
			ends.append(int(ev.get("uid", -1)))
			assert_true(ev.has("player_hp") and ev.has("player_shield") and ev.has("enemy_hp") and ev.has("enemy_tile"), "enemy_action_end has incremental snapshot")
			open_uid = -1
		elif t == "enemy_attack":
			has_attack = true
			assert_true(ev.has("hit_player") and ev.has("dodged") and ev.has("dmg"), "enemy_attack has hit_player/dodged/dmg")
		elif t == "eot_settlement":
			has_eot = true
		elif t == "turn_start":
			has_turn_start = true
	assert_eq(nested_violation, false, "enemy_action_start/end properly paired without nesting")
	assert_eq(starts.size(), 2, "two enemies emitted two start boundaries")
	assert_eq(starts, ends, "enemy_action_end order matches start order")
	assert_true(has_attack, "enemy_attack emitted during enemy turn")
	assert_true(has_eot, "eot_settlement emitted after enemy turn")
	assert_true(has_turn_start, "turn_start emitted for next turn")
	return true


func test_melee_pursuit_ai_and_wall_corner() -> bool:
	# 1. Start in range -> player retreats mid-turn -> enemy whiffs (dodged), then switches to pursuit on next turn!
	var eng: BattleEngine = _fresh_2d_engine("z1_riot_pair", "furnace", 4101)
	var st: BattleState = eng.state
	st.enemies[1]["alive"] = false
	var e0: Dictionary = st.enemies[0]
	e0["tile"] = 9 # (3,1) front_2 covers 8(2,1), 7(1,1), 2(2,0), 14(2,2)
	st.player_tile = 7 # in range at turn start
	eng.refresh_enemy_turn_intents()
	assert_eq(bool(e0.get("planned_pursuit", true)), false, "riot_unit in range plans normal attack, not pursuit")
	assert_true(GridSystem.get_danger_tiles(st).has(7), "danger tiles include player tile 7 when attacking")

	# Player retreats to wall corner x=0 (tile 6) mid-turn -> enemy misses this turn!
	st.player_tile = 6
	var hp_before_miss: int = st.player_hp
	eng.drain_visual_events()
	eng.end_turn([])
	assert_eq(st.player_hp, hp_before_miss, "retreating mid-turn dodges committed melee attack")
	assert_eq(st.stats_red_box_dodged, 1, "dodged counter incremented when escaping red box")
	assert_eq(st.stats_pursuits, 0, "did not teleport into pursuit mid-turn")

	# Next turn (action 0 again on turn 3, or reset action_index=0 to test turn-start pursuit immediately):
	e0["action_index"] = 0
	e0["shield"] = 0
	eng.refresh_enemy_turn_intents()
	assert_eq(bool(e0.get("planned_pursuit", false)), true, "out-of-range riot_unit switches to planned_pursuit at turn start")
	assert_eq(GridSystem.get_danger_tiles(st).is_empty(), true, "pursuing enemy draws no fake red danger box")
	var dest_preview: int = int(e0.get("planned_pursuit_dest", -1))
	assert_eq(dest_preview, 8, "riot_unit plans 1-step pursuit across midline 9->8 (x=2)")

	# End turn: riot_unit crosses midline into x=2, gains 250 pursuit shield, keeps action_index=0!
	eng.end_turn([])
	assert_eq(int(e0.get("tile", -1)), 8, "riot_unit crossed midline to tile 8 (x=2)")
	assert_eq(int(e0.get("shield", 0)), 250, "riot_unit gained 250 pursuit shield")
	assert_eq(st.stats_pursuits, 1, "stats_pursuits incremented")
	assert_eq(int(e0.get("action_index", -1)), 0, "action_index held so melee attack fires next turn")
	assert_eq(bool(e0.get("planned_pursuit", true)), false, "now in range at tile 8, next turn threatens melee attack on tile 6")
	assert_true(GridSystem.get_danger_tiles(st).has(6), "player at wall corner tile 6 is now inside riot_unit front_2!")

	# 2. gravity_well roots enemy and prevents pursuit movement
	var r_eng: BattleEngine = _fresh_2d_engine("z1_alley_ambush", "singularity", 4102)
	var rst: BattleState = r_eng.state
	rst.enemies[0]["alive"] = false
	var hound: Dictionary = rst.enemies[1]
	hound["tile"] = 17 # (5,2), hound has pursuit_steps=2
	rst.player_tile = 6 # (0,1)
	GridSystem.place_tile(rst, 17, "gravity_well", 2, r_eng, false)
	r_eng.refresh_enemy_turn_intents()
	assert_eq(bool(hound.get("planned_pursuit", true)), false, "rooted hound cannot plan pursuit")
	assert_eq(int(hound.get("tile", -1)), 17, "rooted hound stays at tile 17")

	# 3. 2-wide boss_sweeper pursuit crosses midline respecting same-row footprint
	var b_eng: BattleEngine = _fresh_2d_engine("z1_boss_sweeper", "furnace", 4103)
	var bst: BattleState = b_eng.state
	bst.enemies[1]["alive"] = false
	var boss: Dictionary = bst.enemies[0]
	boss["tile"] = 10 # (4,1)-(5,1), front_3 from x=4 covers x=1..3, misses x=0
	boss["action_index"] = 0
	bst.player_tile = 6 # (0,1)
	b_eng.refresh_enemy_turn_intents()
	assert_eq(bool(boss.get("planned_pursuit", false)), true, "2-wide boss plans pursuit when player at x=0")
	b_eng.end_turn([])
	assert_eq(int(boss.get("tile", -1)), 9, "2-wide boss advanced 1 step to 9..10")
	assert_eq(GridSystem.enemy_footprint(bst, boss), [9, 10] as Array[int], "2-wide boss footprint stayed same-row")

	# 4. Wall corner (x=0) slam deals 400 collision damage when pushed left
	var w_eng: BattleEngine = _fresh_2d_engine("z1_steam_elite", "furnace", 4104)
	var wst: BattleState = w_eng.state
	wst.player_tile = 6 # (0,1) left wall
	wst.player_shield = 0
	var hp_pre_wall: int = wst.player_hp
	GridSystem.displace_unit_dir(wst, "player", 0, GridSystem.DIR_LEFT, 1, w_eng)
	assert_eq(wst.player_tile, 6, "player blocked by x=0 wall")
	assert_eq(hp_pre_wall - wst.player_hp, 400, "x=0 wall corner collision dealt 400 dmg")
	return true


func test_emp_field_and_enemy_residual_terrain() -> bool:
	# 1. raider_unit action 2 (投掷扳手) leaves emp_field on player tile; next turn EP-1 & +20% vuln
	var eng: BattleEngine = _fresh_2d_engine("z1_alley_ambush", "furnace", 4201)
	var st: BattleState = eng.state
	st.enemies[1]["alive"] = false
	var raider: Dictionary = st.enemies[0]
	raider["action_index"] = 1 # turn 2: 投掷扳手 (global_player + emp_field 2T)
	st.player_tile = 7
	eng.refresh_enemy_turn_intents()
	eng.end_turn([])
	assert_eq(str(st.tile_effects[7].get("kind", "")), "emp_field", "raider wrench placed emp_field at player tile 7")
	assert_eq(st.ep, st.ep_max - 1, "standing on emp_field at turn start reduced EP by 1")
	assert_true(st.player_statuses.has("emp_vuln"), "standing on emp_field applied emp_vuln (+20%)")

	# EP never drops below 1 on emp_field (anti-deadlock)
	st.ep_max = 1
	GridSystem.place_tile(st, st.player_tile, "emp_field", 2, eng, false)
	st.enemies[0]["action_index"] = 1
	eng.end_turn([])
	assert_eq(st.ep, 1, "emp_field keeps player EP >= 1 to prevent deadlock")

	# Player takes +20% damage from enemy attack while emp_vuln is active
	var v_eng: BattleEngine = _fresh_2d_engine("z1_riot_pair", "furnace", 4202)
	var vst: BattleState = v_eng.state
	vst.enemies[1]["alive"] = false
	vst.enemies[0]["tile"] = 8
	vst.enemies[0]["action_index"] = 0 # 900 dmg
	vst.player_tile = 7
	vst.player_shield = 0
	vst.player_statuses["emp_vuln"] = { "value": 20, "turns": 1 }
	v_eng.refresh_enemy_turn_intents()
	var hp_pre_emp_hit: int = vst.player_hp
	v_eng.end_turn([])
	# 900 * 1.2 = 1080
	assert_eq(hp_pre_emp_hit - vst.player_hp, 1080, "emp_vuln increased incoming enemy attack 900 -> 1080 (+20%)")

	# 2. Bidirectional: enemy standing on emp_field takes +20% damage!
	var b_eng: BattleEngine = _fresh_2d_engine("z1_riot_pair", "furnace", 4203)
	var bst: BattleState = b_eng.state
	bst.enemies[1]["alive"] = false
	var be0: Dictionary = bst.enemies[0]
	be0["weak"] = ""
	be0["resist"] = ""
	be0["shield"] = 0
	be0["hp"] = 5000
	be0["tile"] = 9
	GridSystem.place_tile(bst, 9, "emp_field", 2, b_eng, false)
	b_eng.deal_calculated_damage_to_enemy(int(be0.get("uid", -1)), 1000, 0, 0, false, "universal")
	assert_eq(int(be0.get("hp", 0)), 3800, "enemy on emp_field took 1200 (+20%) from 1000 dmg")

	# 3. steam_walker (喷涌蒸汽) leaves fire (2T) at target/player tile
	var sw_eng: BattleEngine = _fresh_2d_engine("z1_steam_elite", "furnace", 4204)
	var swst: BattleState = sw_eng.state
	swst.enemies[1]["alive"] = false
	swst.enemies[0]["tile"] = 9
	swst.enemies[0]["action_index"] = 0 # 喷涌蒸汽 front_3 + fire
	swst.player_tile = 7
	sw_eng.refresh_enemy_turn_intents()
	sw_eng.end_turn([])
	assert_eq(str(swst.tile_effects[7].get("kind", "")), "fire", "steam_walker spray placed fire at player tile 7")
	return true


func test_move_to_tile_and_forward_lunge() -> bool:
	# 1. tactical_dash (move_to_tile): accepts 1..2 Manhattan empty tiles, rejects >2 / occupied, forward bonus +25%
	var eng: BattleEngine = _fresh_2d_engine("z1_riot_pair", "catapult", 4301)
	var st: BattleState = eng.state
	st.enemies[1]["alive"] = false
	var e0: Dictionary = st.enemies[0]
	e0["tile"] = 10 # (4,1)
	e0["weak"] = ""
	e0["resist"] = ""
	e0["shield"] = 0
	e0["hp"] = 5000
	st.player_tile = 7 # (1,1), distance to 10 is 3
	st.player_shield = 0
	st.ep = 4
	var td: CardInstance = _make_hand_card(eng, "tactical_dash")
	assert_eq(bool(eng.can_play_card(td.instance_id, { "tile": 10 }).get("ok", false)), false, "move_to_tile rejects occupied tile")
	assert_eq(bool(eng.can_play_card(td.instance_id, { "tile": 5 }).get("ok", false)), false, "move_to_tile rejects Manhattan distance > 2")
	assert_eq(bool(eng.can_play_card(td.instance_id, { "tile": 8 }).get("ok", false)), true, "move_to_tile accepts empty tile at distance 1")
	assert_eq(bool(eng.can_play_card(td.instance_id, { "tile": 14 }).get("ok", false)), true, "move_to_tile accepts diagonal empty tile at Manhattan 2")

	# Move forward from 7 (dist 3) to 9 (dist 1) -> +450 shield AND +25% next attack damage!
	var res_td: Dictionary = eng.play_card(td.instance_id, { "tile": 9 })
	assert_eq(bool(res_td.get("ok", false)), true, "tactical_dash played to tile 9")
	assert_eq(st.player_tile, 9, "player moved to tile 9")
	assert_eq(st.player_shield, 450, "tactical_dash granted 450 shield")
	assert_eq(st.next_damage_bonus_pct, 25, "moving closer granted +25% forward advance damage bonus")

	# Moving AWAY with a second tactical_dash does NOT add forward bonus
	st.next_damage_bonus_pct = 0
	var td2: CardInstance = _make_hand_card(eng, "tactical_dash")
	eng.play_card(td2.instance_id, { "tile": 7 })
	assert_eq(st.player_tile, 7, "player moved back to tile 7")
	assert_eq(st.next_damage_bonus_pct, 0, "retreating does not grant forward bonus")

	# 2. forward_lunge: steps 1 toward nearest enemy, deals 650 dmg, NO knockback, kinetic adds +300 shield
	st.current_element = "kinetic"
	st.player_shield = 0
	st.ep = 4
	e0["tile"] = 10
	e0["hp"] = 5000
	var fl: CardInstance = _make_hand_card(eng, "forward_lunge")
	var res_fl: Dictionary = eng.play_card(fl.instance_id, { "enemy_uid": int(e0.get("uid", -1)) })
	assert_eq(bool(res_fl.get("ok", false)), true, "forward_lunge plays cleanly")
	assert_eq(st.player_tile, 8, "forward_lunge stepped player forward 7->8")
	assert_eq(int(e0.get("tile", -1)), 10, "forward_lunge did NOT knock enemy back")
	assert_eq(int(e0.get("hp", 0)), 4350, "forward_lunge dealt 650 base kinetic dmg")
	assert_eq(st.player_shield, 300, "forward_lunge kinetic branch added +300 shield")
	return true
