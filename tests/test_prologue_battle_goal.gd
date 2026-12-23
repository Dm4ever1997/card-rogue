extends SceneTree

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	var tests: Array[String] = [
		"test_survive_8_turns_exact_boundary",
		"test_survive_early_clear_does_not_end_early",
		"test_survive_player_death_on_turn_8_is_defeat",
		"test_survive_player_eot_hazard_death_on_turn_8_is_defeat",
		"test_default_defeat_all_unchanged",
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


func _load_gd() -> GameData:
	var res: Dictionary = DataLoader.load_all("res://data")
	return res.get("data") as GameData


func test_survive_8_turns_exact_boundary() -> bool:
	var gd: GameData = _load_gd()
	assert_true(gd != null, "GameData loaded")
	if gd == null:
		return true

	var eng: BattleEngine = BattleEngine.create_battle(
		gd,
		"z1_boss_sweeper",
		"furnace",
		39804,
		[],
		[],
		{
			"weather_pool_override": "prologue_calm",
			"objective": { "type": "survive_turns", "turns": 8 },
			"player_max_hp": 50000,
			"player_hp": 50000,
		}
	)
	assert_eq(eng.state.goal_type, "survive_turns", "goal_type set to survive_turns")
	assert_eq(eng.state.goal_turns, 8, "goal_turns set to 8")
	assert_eq(eng.state.turn, 1, "starts on turn 1")
	assert_eq(eng.state.result, "ongoing", "turn 1 ongoing")

	# Turns 1 through 7: must stay ongoing even after enemy turn & EoT settlement
	for t: int in range(1, 8):
		assert_eq(eng.state.turn, t, "before end_turn on turn %d" % t)
		var r: Dictionary = eng.end_turn([])
		assert_true(bool(r.get("ok", false)), "end_turn %d ok" % t)
		assert_eq(eng.state.result, "ongoing", "after turn %d still ongoing" % t)

	# Now on turn 8 start: MUST STILL BE ONGOING (not won early at turn 8 start!)
	assert_eq(eng.state.turn, 8, "now on turn 8")
	assert_eq(eng.state.result, "ongoing", "turn 8 player phase still ongoing")
	assert_true(not eng.state.get_alive_enemies().is_empty(), "enemies still alive on turn 8")

	# Completing turn 8 end_turn (enemy turn + EoT settlement) triggers victory
	var r8: Dictionary = eng.end_turn([])
	assert_true(bool(r8.get("ok", false)), "end_turn 8 ok")
	assert_eq(eng.state.result, "victory", "survive 8 turns wins after turn 8 EoT")
	assert_eq(eng.state.phase, "victory", "phase set to victory")
	assert_eq(eng.state.turn, 8, "turn counter is 8 at victory")
	return true


func test_survive_early_clear_does_not_end_early() -> bool:
	var gd: GameData = _load_gd()
	var eng: BattleEngine = BattleEngine.create_battle(
		gd,
		"z1_riot_pair",
		"furnace",
		39804,
		[],
		[],
		{
			"weather_pool_override": "prologue_calm",
			"objective": { "type": "survive_turns", "turns": 8 },
		}
	)
	eng.drain_visual_events()

	# Kill all enemies on Turn 1
	for e: Dictionary in eng.state.get_alive_enemies():
		eng.deal_direct_damage_to_enemy(int(e.get("uid", -1)), 999999, true, "test_clear")
	eng._check_battle_end(false)

	assert_true(eng.state.get_alive_enemies().is_empty(), "all enemies dead on turn 1")
	assert_eq(eng.state.result, "ongoing", "survive_turns does NOT end early when all enemies die")
	assert_true(eng.state.survive_cleared_notified, "survive_cleared_notified flagged")

	var evs: Array[Dictionary] = eng.drain_visual_events()
	var has_cleared_ev: bool = false
	for ev: Dictionary in evs:
		if str(ev.get("type", "")) == "survive_cleared":
			has_cleared_ev = true
			break
	assert_true(has_cleared_ev, "emits survive_cleared visual event")

	var has_cleared_log: bool = false
	for l: String in eng.state.logs:
		if l.contains("SURVIVE_ENEMIES_CLEARED"):
			has_cleared_log = true
			break
	assert_true(has_cleared_log, "records SURVIVE_ENEMIES_CLEARED log")

	# Continue ending turns through turn 7 -> still ongoing; turn 8 -> victory
	for _t: int in range(1, 8):
		eng.end_turn([])
		assert_eq(eng.state.result, "ongoing", "cleared survive battle stays ongoing through turn %d" % eng.state.turn)
	eng.end_turn([])
	assert_eq(eng.state.result, "victory", "cleared survive battle wins at turn 8 EoT")
	return true


func test_survive_player_death_on_turn_8_is_defeat() -> bool:
	var gd: GameData = _load_gd()
	var eng: BattleEngine = BattleEngine.create_battle(
		gd,
		"z1_boss_sweeper",
		"furnace",
		39804,
		[],
		[],
		{
			"weather_pool_override": "prologue_calm",
			"objective": { "type": "survive_turns", "turns": 8 },
			"player_max_hp": 50000,
			"player_hp": 50000,
		}
	)
	for _t: int in range(1, 8):
		eng.end_turn([])
	assert_eq(eng.state.turn, 8, "reached turn 8")
	# Set player HP to 1 and place next to sweeper so enemy turn kills player on turn 8
	eng.state.player_hp = 1
	eng.state.player_shield = 0
	eng.state.player_dodge = 0
	# Force an enemy to be guaranteed in attack range (give player overheat_residue or direct tile)
	# Also ensure at least one enemy hits or place fire under player; here test enemy turn death directly:
	var sweeper: Dictionary = eng.state.get_alive_enemies()[0]
	sweeper["planned_pursuit"] = false
	sweeper["action_index"] = 2 # boss_sweeper action 3 = tiles_0_1_2 (hits player at tile 7? Wait: let's put player on tile 1!)
	eng.state.player_tile = 1
	var r8: Dictionary = eng.end_turn([])
	assert_true(bool(r8.get("ok", false)), "turn 8 end_turn executed")
	assert_eq(eng.state.player_hp, 0, "player died during turn 8 enemy action")
	assert_eq(eng.state.result, "defeat", "player death on turn 8 overrides survive_turns victory")
	return true


func test_survive_player_eot_hazard_death_on_turn_8_is_defeat() -> bool:
	var gd: GameData = _load_gd()
	var eng: BattleEngine = BattleEngine.create_battle(
		gd,
		"z1_riot_pair",
		"furnace",
		39804,
		[],
		[],
		{
			"weather_pool_override": "prologue_calm",
			"objective": { "type": "survive_turns", "turns": 8 },
			"player_max_hp": 50000,
			"player_hp": 50000,
		}
	)
	# Clear enemies so only EoT hazard (overheat_residue in hand) acts on turn 8
	for e: Dictionary in eng.state.get_alive_enemies():
		eng.deal_direct_damage_to_enemy(int(e.get("uid", -1)), 999999, true, "test_clear")
	for _t: int in range(1, 8):
		eng.end_turn([])
	assert_eq(eng.state.turn, 8, "reached turn 8 for EoT death check")
	eng.state.player_hp = 100
	eng.state.player_shield = 0
	eng._create_card_instance("overheat_residue", [] as Array[String], eng.state.hand)
	eng.end_turn([])
	assert_eq(eng.state.player_hp, 0, "overheat_residue killed player at turn 8 EoT")
	assert_eq(eng.state.result, "defeat", "EoT death on turn 8 is defeat, NOT victory")
	return true


func test_default_defeat_all_unchanged() -> bool:
	var gd: GameData = _load_gd()
	var eng: BattleEngine = BattleEngine.create_battle(gd, "z1_riot_pair", "furnace", 39801)
	assert_eq(eng.state.goal_type, "defeat_all", "default goal_type is defeat_all")
	assert_eq(eng.state.goal_turns, 0, "default goal_turns is 0")
	for e: Dictionary in eng.state.get_alive_enemies():
		eng.deal_direct_damage_to_enemy(int(e.get("uid", -1)), 999999, true, "test_kill")
	eng._check_battle_end(false)
	assert_eq(eng.state.result, "victory", "default defeat_all wins immediately when enemies die")
	return true
