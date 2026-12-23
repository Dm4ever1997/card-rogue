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
	var e0_uid: int = int(e0.get("uid", -1))
	e0["hp"] = 5000
	e0["shield"] = 0
	e0["weak"] = ""
	e0["resist"] = ""
	e0["tile"] = 3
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
	f_eng.state.enemies[1]["action_index"] = 0 # front_2, friendly_fire=true, dmg=600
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
	# opening_wells placed gravity_well under enemies at tile 3 and 4
	assert_eq(str(eng.state.tile_effects[3].get("kind", "")), "gravity_well", "opening_wells tile 3")
	assert_eq(str(eng.state.tile_effects[4].get("kind", "")), "gravity_well", "opening_wells tile 4")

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
